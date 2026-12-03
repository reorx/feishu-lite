"""Mock datasets exercise real services; showcase content is deliberately not pinned."""

import asyncio
import json
from datetime import datetime
from pathlib import Path

import pytest
from feishu_lite.mock import Dataset, MockSource, create_mock_app


@pytest.mark.asyncio
async def test_injection_is_authenticated_mock_only_and_uses_push_pipeline(tmp_path):
    from httpx import ASGITransport, AsyncClient
    from feishu_lite.api import create_app

    root = fixture(tmp_path / 'data')
    original = (root / 'messages.json').read_bytes()
    app = create_mock_app(Dataset.load(root), tmp_path / 'home', 'token')
    async with app.router.lifespan_context(app):
        service = app.state.chat
        await service.sync_feed()
        await service.mark_read('c')
        queue = service.subscribe()
        async with AsyncClient(transport=ASGITransport(app=app), base_url='http://mock') as client:
            payload = {'chat_id': 'c', 'sender_id': 'a', 'text': 'injected'}
            assert (await client.post('/mock/messages', json=payload)).status_code == 401
            client.headers['Authorization'] = 'Bearer token'
            response = await client.post('/mock/messages', json=payload)
            assert response.status_code == 200
            message = response.json()
            assert message['position'] == 2 and not message['is_self']
            while not queue.empty():
                event, body = queue.get_nowait()
                if event == 'message.new':
                    break
            assert event == 'message.new'
            assert body['message']['id'] == message['id']
            assert body['chat']['unread'] == 1
            await service.sync_feed()
            assert service.list_chats()[0].unread == 1
            assert (await service.get_messages('c'))[-1].id == message['id']
            assert (await client.post('/mock/messages', json={**payload, 'sender_id': 'missing'})).status_code == 404
            assert (await client.post('/mock/messages', json={**payload, 'chat_id': 'missing'})).status_code == 404
            assert (await client.post('/mock/messages', json={**payload, 'sender_id': 'me'})).status_code == 422
        service.unsubscribe(queue)
        production = create_app(service, 'token')
        async with AsyncClient(
            transport=ASGITransport(app=production), base_url='http://real', headers={'Authorization': 'Bearer token'}
        ) as client:
            assert (await client.post('/mock/messages', json=payload)).status_code == 404
    assert (root / 'messages.json').read_bytes() == original


def fixture(root):
    root.mkdir(exist_ok=True)
    chat = {
        'me': {'id': 'me', 'name': 'Test'},
        'users': [{'id': 'a', 'name': 'Alice'}],
        'chats': [
            {
                'id': 'c',
                'name': 'Room',
                'unread': 2,
                'messages': [
                    {'id': 'm', 'sender_id': 'a', 'time': {'day': -1, 'time': '09:30'}, 'text': 'hello'},
                    {
                        'id': 'v',
                        'sender_id': 'me',
                        'time': 1700000000,
                        'type': 'video_chat',
                        'meeting': {'topic': 'Review', 'number': '123456789'},
                    },
                ],
            }
        ],
    }
    mail = {
        'address': 'me@example.com',
        'folders': [{'id': 'INBOX', 'name': 'Inbox', 'supported': True}],
        'messages': [
            {
                'uid': i,
                'subject': f'Mail {i}',
                'time': {'day': 0, 'time': '10:00'},
                'body': {'kind': 'html', 'source': '<b>hello</b><script>bad()</script>'},
            }
            for i in range(1, 103)
        ],
    }
    (root / 'messages.json').write_text(json.dumps(chat))
    (root / 'emails.json').write_text(json.dumps(mail))
    return root


def test_relative_time_and_validation(tmp_path):
    data = Dataset.load(fixture(tmp_path), now=datetime(2026, 10, 21, 18))
    assert data.chat.chats[0].messages[0].time.resolve(data.now) == int(datetime(2026, 10, 20, 9, 30).timestamp())
    (tmp_path / 'messages.json').write_text('{"chats": [{}]}')
    with pytest.raises(ValueError, match='messages.json'):
        Dataset.load(tmp_path)
    with pytest.raises(ValueError, match='directory'):
        Dataset.load(tmp_path / 'missing')


@pytest.mark.asyncio
async def test_source_methods_reset_and_no_stream_arrivals(tmp_path):
    root = fixture(tmp_path)
    before = (root / 'messages.json').read_bytes()
    source = MockSource(Dataset.load(root))
    assert (await source.restore()).id == 'me'
    assert (await source.user_names(['a'])) == {'a': 'Alice'}
    assert len(await source.list_feed(1)) == 1
    messages = await source.pull_history('c', [0, 1])
    assert messages[1].is_self and 'https://vc.feishu.cn/w/123456789' in messages[1].text
    sent = await source.send_text('c', 'sent')
    assert sent.position == 2 and sent.is_self
    await source.mark_read('c', 2)
    assert (await source.get_chat('c')).unread == 0
    connected = asyncio.Event()
    task = asyncio.create_task(source.stream(connected.set, lambda _: pytest.fail('unexpected push')))
    await asyncio.wait_for(connected.wait(), 1)
    await source.keepalive()
    task.cancel()
    await asyncio.gather(task, return_exceptions=True)
    fresh = MockSource(Dataset.load(root))
    assert (await fresh.get_chat('c')).unread == 2
    assert (root / 'messages.json').read_bytes() == before


@pytest.mark.asyncio
async def test_real_services_mail_import_pages_body_seen_and_chat(tmp_path):
    root = fixture(tmp_path / 'data')
    app = create_mock_app(Dataset.load(root), tmp_path / 'home', 'token')
    async with app.router.lifespan_context(app):
        mail = app.state.mail
        await mail.refresh()
        assert mail.status().state == 'online'
        assert mail.status().pending == []
        page = await mail.messages()
        assert len(page.items) == 100
        assert len((await mail.messages(cursor=page.next_cursor)).items) == 2
        message = page.items[0]
        body = await mail.body(message.id)
        assert '<script>' not in body.content and 'hello' in body.content
        assert mail.summary(message.id).unread
        await mail.read(message.id)
        assert not mail.summary(message.id).unread
        assert mail.status().unread_count == 101
        status = mail.status()
        read_ids = await mail.read_all(status.mail_account_id, status.uidvalidity, before_uid=status.sync_next)
        assert len(read_ids) == 101
        assert mail.status().unread_count == 0
        assert not any(item.unread for item in (await mail.messages()).items)
        chat = app.state.chat
        await chat.sync_feed()
        assert len(await chat.get_messages('c')) == 2
        await chat.mark_read('c')
        assert chat.list_chats()[0].unread == 0
        assert (await chat.send_text('c', 'local')).is_self


@pytest.mark.asyncio
async def test_missing_files_stay_local(tmp_path):
    app = create_mock_app(Dataset.load(tmp_path), tmp_path / 'home', 'token')
    async with app.router.lifespan_context(app):
        assert app.state.mail.status().state == 'unconfigured'
        assert (await app.state.chat.source.restore()).id == 'mock-me'
        assert await app.state.chat.source.list_feed(100) == []


def test_showcase_loads():
    Dataset.load(Path(__file__).parents[2] / 'mock-data/showcase')


@pytest.mark.parametrize(
    ('topic', 'number'),
    [
        ('测试会议', '123456789'),
        ('', '123456789'),
        ('第一行\n会议号：标题的一部分\n第二行', '123456789'),
        ('前导零会议', '001002003'),
    ],
)
@pytest.mark.asyncio
async def test_mock_meeting_matches_protocol_render(tmp_path, topic, number):
    from larkx.proto import lark_all_pb2 as L
    from feishu_lite.render import render_content

    root = fixture(tmp_path)
    chat = json.loads((root / 'messages.json').read_text())
    chat['chats'][0]['messages'][1]['meeting'] = {'topic': topic, 'number': number}
    (root / 'messages.json').write_text(json.dumps(chat))
    source = MockSource(Dataset.load(root))
    message = (await source.pull_history('c', [1]))[0]
    content = L.entities.VideoChatContent()
    content.type = 1
    content.meetingCard.topic = topic
    content.meetingCard.meetNumber = number
    assert message.type == 'video_chat'
    assert message.text == render_content(19, content.SerializeToString())


@pytest.mark.parametrize('number', ['１２３４５６７８９', '١٢٣٤٥٦٧٨٩'])
def test_mock_meeting_rejects_non_ascii_number(tmp_path, number):
    root = fixture(tmp_path)
    chat = json.loads((root / 'messages.json').read_text())
    chat['chats'][0]['messages'][1]['meeting']['number'] = number
    (root / 'messages.json').write_text(json.dumps(chat))
    with pytest.raises(ValueError, match='messages.json'):
        Dataset.load(root)


def test_mock_import_does_not_load_protocol_client(tmp_path):
    import subprocess
    import sys

    script = tmp_path / 'check_mock_import.py'
    script.write_text(
        'import sys\n'
        'from feishu_lite.mock import Dataset, MockSource\n'
        'MockSource(Dataset.load(__import__("pathlib").Path(sys.argv[1])))\n'
        'assert not any(m == "larkx" or m.startswith("larkx.") for m in sys.modules)\n'
    )
    result = subprocess.run(
        [sys.executable, str(script), str(fixture(tmp_path / 'data'))], text=True, capture_output=True
    )
    assert result.returncode == 0, result.stderr


@pytest.mark.asyncio
async def test_image_validation_and_bytes(tmp_path):
    from PIL import Image

    root = fixture(tmp_path)
    (root / 'images').mkdir()
    Image.new('RGB', (4, 4)).save(root / 'images/test.png')
    chat = json.loads((root / 'messages.json').read_text())
    message = chat['chats'][0]['messages'][0]
    message.update(type='image', image='images/test.png')
    (root / 'messages.json').write_text(json.dumps(chat))
    source = MockSource(Dataset.load(root))
    from feishu_lite.render import render_content

    assert (await source.pull_history('c', [0]))[0].text == render_content(5, b'')
    assert await source.fetch_image((await source.pull_history('c', [0]))[0]) == (root / 'images/test.png').read_bytes()
    message['image'] = '../outside.png'
    (root / 'messages.json').write_text(json.dumps(chat))
    with pytest.raises(ValueError, match='messages.json image'):
        Dataset.load(root)


def test_cli_rejects_invalid_fixture_without_real_storage(tmp_path):
    import os
    import subprocess
    import sys

    env = dict(os.environ, FEISHU_LITE_HOME=str(tmp_path / 'real-home'), FEISHU_LITE_TOKEN='test')
    result = subprocess.run(
        [str(Path(sys.executable).with_name('feishu-lite-backend')), '--mock-data', str(tmp_path / 'absent')],
        env=env,
        text=True,
        capture_output=True,
    )
    assert result.returncode == 2
    assert 'directory does not exist' in result.stderr
    assert not (tmp_path / 'real-home').exists()


@pytest.mark.parametrize('exit_path', ['sigterm', 'parent_gone', 'startup_failure'])
def test_mock_process_removes_storage_on_exit(tmp_path, exit_path):
    import os
    import re
    import socket
    import subprocess
    import sys
    import time

    root = fixture(tmp_path / 'data')
    log_path = tmp_path / 'server.log'
    env = dict(os.environ, FEISHU_LITE_TOKEN='test')
    env.pop('FEISHU_LITE_PARENT_PID', None)
    parent = None
    if exit_path == 'parent_gone':
        parent = subprocess.Popen(['sleep', '30'])
        env['FEISHU_LITE_PARENT_PID'] = str(parent.pid)
    with socket.socket() as port_owner:
        port_owner.bind(('127.0.0.1', 0))
        port = port_owner.getsockname()[1]
        if exit_path == 'startup_failure':
            port_owner.listen()
        else:
            port_owner.close()
        with log_path.open('w') as log:
            process = subprocess.Popen(
                [
                    str(Path(sys.executable).with_name('feishu-lite-backend')),
                    '--mock-data',
                    str(root),
                    '--port',
                    str(port),
                ],
                env=env,
                stdout=log,
                stderr=log,
            )
            try:
                deadline = time.monotonic() + 10
                while time.monotonic() < deadline:
                    output = log_path.read_text()
                    if 'Uvicorn running' in output or process.poll() is not None:
                        break
                    time.sleep(0.05)
                assert 'mock storage:' in output, output
                directory = Path(re.search(r'mock storage: ([^;]+);', output).group(1))
                if exit_path == 'sigterm':
                    assert process.poll() is None, output
                    process.terminate()
                elif parent:
                    parent.terminate()
                    parent.wait(timeout=3)
                process.wait(timeout=10)
                assert not directory.exists(), log_path.read_text()
            finally:
                if process.poll() is None:
                    process.kill()
                    process.wait()
                if parent and parent.poll() is None:
                    parent.terminate()
                    parent.wait()
                # Failed reproduction must not leave its test database behind.
                import shutil

                for path in re.findall(r'mock storage: ([^;]+);', log_path.read_text()):
                    shutil.rmtree(path, ignore_errors=True)
