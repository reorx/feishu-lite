"""Exercise feed generation against Sparkle's real signing tool with a disposable test key."""
import base64
import os
from pathlib import Path
import plistlib
import subprocess
import tempfile
import unittest
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]
SIGN = ROOT / '.build/SparkleTools/2.10.0/bin/sign_update'
NS = {'s': 'http://www.andymatuschak.org/xml-namespaces/sparkle'}


@unittest.skipUnless(SIGN.exists(), 'Run scripts/release/sparkle-tools.sh first')
class SparkleFeedTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.app = self.root / 'FeishuLite.app'
        (self.app / 'Contents').mkdir(parents=True)
        self.key = self.root / 'test.key'
        self.key.write_bytes(base64.b64encode(bytes(range(32))))
        self.dmg = self.root / 'FeishuLite-1.2.3.dmg'
        self.dmg.write_bytes(b'synthetic dmg bytes for signature test')
        self.feed = self.root / 'appcast.xml'
        self.plist = {'CFBundleShortVersionString': '1.2.3', 'CFBundleVersion': '42', 'LSMinimumSystemVersion': '14.0', 'SUPublicEDKey': 'A6EHv/POEL4dcN0Y50vAmWfk1jCbpQ1fHdyGZBJVMbg='}

    def render(self):
        (self.app / 'Contents/Info.plist').write_bytes(plistlib.dumps(self.plist))
        return subprocess.run(['bash', str(ROOT / 'scripts/release/render-appcast.sh'), str(self.app), str(self.dmg), str(self.feed)],
                              capture_output=True, text=True,
                              env={**os.environ, 'SPARKLE_PRIVATE_KEY_FILE': str(self.key), 'SIGN_UPDATE': str(SIGN)})

    def test_feed_pins_version_build_and_final_bytes(self):
        result = self.render()
        self.assertEqual(result.returncode, 0, result.stderr)
        items = ET.parse(self.feed).findall('./channel/item')
        self.assertEqual(len(items), 1)
        self.assertEqual(items[0].findtext('s:version', namespaces=NS), '42')
        self.assertEqual(items[0].findtext('s:minimumSystemVersion', namespaces=NS), '14.0')
        enclosure = items[0].find('enclosure')
        self.assertEqual(enclosure.attrib['length'], str(self.dmg.stat().st_size))
        self.assertEqual(enclosure.attrib['url'], 'https://github.com/reorx/feishu-lite/releases/download/v1.2.3/FeishuLite-1.2.3.dmg')
        signature = enclosure.attrib['{' + NS['s'] + '}edSignature']
        self.dmg.write_bytes(b'tampered')
        check = subprocess.run([str(SIGN), '--ed-key-file', str(self.key), '--verify', str(self.dmg), signature], capture_output=True)
        self.assertNotEqual(check.returncode, 0)

    def test_invalid_metadata_does_not_publish_feed(self):
        for key, value in [('CFBundleVersion', 'oops'), ('CFBundleShortVersionString', '1.2.4'), ('LSMinimumSystemVersion', '<invalid>')]:
            original = self.plist[key]
            self.plist[key] = value
            result = self.render()
            self.assertNotEqual(result.returncode, 0)
            self.assertFalse(self.feed.exists())
            self.plist[key] = original

    def test_signing_with_another_key_cannot_publish_feed(self):
        self.plist['SUPublicEDKey'] = 'TCz+pbKyLG7vMUl11WGoo/N2oa3DynhZ1p9Zy5Wt2SY='
        self.assertNotEqual(self.render().returncode, 0)
        self.assertFalse(self.feed.exists())
