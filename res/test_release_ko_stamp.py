"""Offline checks for the signing Mac's public-app packaging boundary."""
import base64
import importlib.util
import json
import os
from pathlib import Path
import plistlib
import subprocess
import tempfile
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location('release_ko', Path(__file__).with_name('release-ko.py'))
release = importlib.util.module_from_spec(spec)
spec.loader.exec_module(release)


class MacStampTests(unittest.TestCase):
    def stamp(self, key=bytes(32), base='https://app.gujo.io'):
        def profile(command, **kwargs):
            self.assertFalse(kwargs['check'])  # never log the profile's output on error
            detail = 'public key %s (compare with SUPublicEDKey)' % base64.b64encode(key).decode()
            result = {'profile': {'registry': {'base_url': base}}} if command[2] == 'show' else {
                'items': [{'name': 'signing key', 'ok': True, 'detail': detail}]}
            return subprocess.CompletedProcess(command, 0, json.dumps({'ok': True, 'result': result}))

        with patch.dict(os.environ, {'RDK_GUJO_PRODUCT_ID': '42'}), patch.object(release, 'run', profile):
            return release.public_mac_stamp('a' * 40)

    def test_public_connection_icon_uses_approved_pixels_without_overriding_tray(self):
        import runpy
        import xml.etree.ElementTree as ET

        repo = Path(__file__).resolve().parents[1]
        brand = runpy.run_path(str(repo / 'build.py'))['brand_macos_public_app']
        with tempfile.TemporaryDirectory() as directory:
            contents = Path(directory) / 'Contents'
            assets = contents / 'Frameworks/App.framework/Resources/flutter_assets/assets'
            assets.mkdir(parents=True)
            (contents / 'Resources').mkdir()
            (contents / 'Info.plist').write_bytes(plistlib.dumps({}))
            (assets / 'icon.svg').write_bytes((repo / 'flutter/assets/icon.svg').read_bytes())
            brand(directory)
            image = ET.parse(assets / 'icon.svg').find('{http://www.w3.org/2000/svg}image')
            self.assertIsNotNone(image)
            href = image.attrib['{http://www.w3.org/1999/xlink}href']
            self.assertEqual(href.split(',')[0], 'data:image/png;base64')
            self.assertEqual(base64.b64decode(href.split(',')[1]), (repo / 'Packaging/AppIcon.png').read_bytes())
            self.assertFalse((assets / 'icon.png').exists())
            self.assertEqual(
                plistlib.loads((contents / 'Info.plist').read_bytes())['CFBundleDisplayName'],
                'GUJO RustDesk')

    def test_windows_icons_come_from_the_approved_artwork(self):
        import runpy
        import struct

        repo = Path(__file__).resolve().parents[1]
        ico = (repo / 'Packaging/AppIcon.ico').read_bytes()
        reserved, kind, count = struct.unpack_from('<HHH', ico)
        self.assertEqual((reserved, kind), (0, 1))
        sizes = []
        for i in range(count):
            width, height, _, _, planes, bpp, length, offset = struct.unpack_from('<BBBBHHII', ico, 6 + 16 * i)
            frame = ico[offset:offset + length]
            self.assertEqual((planes, bpp, frame[:8]), (1, 32, b'\x89PNG\r\n\x1a\n'))
            self.assertEqual(struct.unpack('>II', frame[16:24]), (width or 256, height or 256))
            sizes.append(width or 256)
        self.assertEqual(sizes, [16, 20, 24, 32, 48, 256])

        brand = runpy.run_path(str(repo / 'build.py'))['brand_windows_release']
        with tempfile.TemporaryDirectory() as directory:
            assets = Path(directory) / 'data/flutter_assets/assets'
            assets.mkdir(parents=True)
            brand(directory)
            svg = (assets / 'icon.svg').read_bytes()
            notice = (Path(directory) / 'Phosphor-LICENSE.txt').read_bytes()
        png = base64.b64encode((repo / 'Packaging/AppIcon.png').read_bytes())
        self.assertIn(b'xlink:href="data:image/png;base64,' + png + b'"', svg)
        self.assertEqual(notice, (repo / 'Packaging/Phosphor-LICENSE.txt').read_bytes())

    def test_public_key_and_product_feed(self):
        stamp = self.stamp()
        self.assertEqual(stamp['GujoProductID'], 42)
        self.assertEqual(stamp['SUFeedURL'], 'https://app.gujo.io/distribution/v1/products/42/appcast.xml')
        self.assertIs(stamp['SASourceDirty'], False)
        self.assertIs(stamp['SUEnableAutomaticChecks'], False)
        self.assertIs(stamp['SUAutomaticallyUpdate'], False)
        with self.assertRaises(release.Failed):
            self.stamp(key=bytes(31))
        with self.assertRaises(release.Failed):
            self.stamp(base='https://example.invalid')

    def test_stamp_only_matching_build_and_public_identity(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            stamp = self.stamp()
            commit = stamp['SASourceCommit']
            for name, value in [('source-commit', commit), ('complete', commit), ('source-tree', 'tree')]:
                (root / name).write_text(value)
            info = root / 'RustDeskPublic.app/Contents/Info.plist'
            info.parent.mkdir(parents=True)
            fields = {'CFBundleIdentifier': 'com.carriez.rustdesk', 'CFBundleExecutable': 'RustDesk'}
            info.write_bytes(plistlib.dumps(fields))
            with self.assertRaises(release.Failed):
                release.stamp_public_mac(root, commit, 'tree', stamp)
            self.assertEqual(plistlib.loads(info.read_bytes()), fields)
            fields.update(CFBundleIdentifier='net.ranode.rustdesk-public', CFBundleExecutable='RustDeskPublic')
            info.write_bytes(plistlib.dumps(fields))
            with self.assertRaises(release.Failed):
                release.stamp_public_mac(root, commit, 'other', stamp)
            release.stamp_public_mac(root, commit, 'tree', stamp)
            self.assertEqual(plistlib.loads(info.read_bytes()), {**fields, **stamp})


if __name__ == '__main__':
    unittest.main()
