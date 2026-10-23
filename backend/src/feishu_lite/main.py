"""Entry point: `feishu-lite-backend --port P` (token in FEISHU_LITE_TOKEN), or `feishu-lite-backend login`."""

import argparse
import json
import asyncio
import logging
import os
import signal
import sys
from tempfile import TemporaryDirectory
from pathlib import Path

import uvicorn

log = logging.getLogger('feishu_lite')

# Stable storage namespace: keep existing credentials, chat/mail DBs and rollback compatibility.
DEFAULT_HOME = Path.home() / 'Library' / 'Application Support' / 'FeishuChat'
PARENT_CHECK_SECONDS = 2


class BackendServer(uvicorn.Server):
    async def shutdown(self, sockets=None):
        # Uvicorn normally drains HTTP before lifespan shutdown. A blocked mail
        # probe/body request cannot drain until its owner is stopped first.
        app = self.config.app
        for listener in self.servers:
            listener.close()
        app.state.chat.close_subscribers()
        await asyncio.gather(app.state.mail.stop(), app.state.chat.stop())
        await super().shutdown(sockets)


def prepare_home() -> Path:
    """Create the data dir with private permissions and point larkx at it (must precede any larkx import)."""
    os.umask(0o077)
    home = Path(os.environ.get('FEISHU_LITE_HOME') or DEFAULT_HOME).expanduser()
    larkx_home = home / 'larkx'
    larkx_home.mkdir(parents=True, exist_ok=True)
    home.chmod(0o700)
    larkx_home.chmod(0o700)
    credentials = larkx_home / 'credentials.json'
    if credentials.exists():
        credentials.chmod(0o600)
    os.environ['LARKX_HOME'] = str(larkx_home)
    return home


def run_server(home: Path, port: int, mock_data=None) -> int:
    token = os.environ.get('FEISHU_LITE_TOKEN')
    if not token:
        print('FEISHU_LITE_TOKEN is required', file=sys.stderr)
        return 2
    from .api import create_app
    from .service import Service
    from .store import Store

    if mock_data is not None:
        from .mock import create_mock_app

        app = create_mock_app(mock_data, home, token)
        # Disposable, private control descriptor; never produced by the real backend.
        control = home / 'control.json'
        control.touch(mode=0o600)
        control.write_text(json.dumps({'url': f'http://127.0.0.1:{port}', 'token': token, 'pid': os.getpid()}))
    else:
        from .source import LarkxSource

        service = Service(LarkxSource(), Store(home / 'cache.db'))
        app = create_app(service, token, mail_path=home / 'mail.db')
    server = BackendServer(
        uvicorn.Config(
            app, host='127.0.0.1', port=port, log_level='info', access_log=False, timeout_graceful_shutdown=0.2
        )
    )
    parent_pid = os.environ.get('FEISHU_LITE_PARENT_PID')
    asyncio.run(_serve(server, int(parent_pid) if parent_pid else None))
    return 0


async def _serve(server: uvicorn.Server, parent_pid: int | None):
    watcher = asyncio.create_task(_exit_with_parent(server, parent_pid)) if parent_pid else None
    try:
        await server.serve()
    finally:
        if watcher:
            watcher.cancel()
            await asyncio.gather(watcher, return_exceptions=True)


async def _exit_with_parent(server: uvicorn.Server, pid: int):
    """The app may die without stopping us (crash, kill -9); `uv run` in between hides our real parent."""
    while True:
        await asyncio.sleep(PARENT_CHECK_SECONDS)
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            log.warning('parent process %s is gone, shutting down', pid)
            server.should_exit = True
            return


def run_login() -> int:
    import qrcode

    from .source import LarkxSource

    source = LarkxSource()

    async def flow():
        qr = qrcode.QRCode(border=1)
        qr.add_data(await source.qr_login_start())
        qr.print_ascii(invert=True)
        print('Scan with Feishu on your phone and confirm.', flush=True)
        status = None
        while status not in ('success', 'expired', 'failed'):
            await asyncio.sleep(2)
            new_status = await source.qr_login_poll()
            if new_status != status:
                print(f'status: {new_status}', flush=True)
            status = new_status
        return status

    return 0 if asyncio.run(flow()) == 'success' else 1


def _exit_mock_on_signal(signum, frame):
    # Uvicorn replays SIGTERM after graceful shutdown. SystemExit unwinds the
    # TemporaryDirectory context instead of letting SIG_DFL skip Python cleanup.
    raise SystemExit(128 + signum)


def main():
    parser = argparse.ArgumentParser(
        prog='feishu-lite-backend', description='FeishuLite local backend (127.0.0.1 REST + SSE)'
    )
    parser.add_argument('--port', type=int, default=18765)
    parser.add_argument('--mock-data', type=Path, help='local JSON dataset; uses disposable storage, no network')
    sub = parser.add_subparsers(dest='command')
    sub.add_parser('login', help='log in by scanning a QR code printed in the terminal')
    args = parser.parse_args()

    logging.basicConfig(level=logging.INFO, format='%(asctime)s %(levelname)s %(name)s: %(message)s')
    if args.mock_data is not None:
        if args.command:
            parser.error('--mock-data cannot be combined with login')
        from .mock import Dataset

        previous_sigterm = signal.signal(signal.SIGTERM, _exit_mock_on_signal)
        try:
            data = Dataset.load(args.mock_data)
            with TemporaryDirectory(prefix='feishu-lite-mock-') as directory:
                log.info('mock storage: %s; dataset: %s', directory, data.root)
                result = run_server(Path(directory), args.port, data)
        except (ValueError, OSError) as error:
            log.error('mock data startup failed: %s', error)
            sys.exit(2)
        finally:
            signal.signal(signal.SIGTERM, previous_sigterm)
        sys.exit(result)
    home = prepare_home()
    if args.command == 'login':
        sys.exit(run_login())
    sys.exit(run_server(home, args.port))
