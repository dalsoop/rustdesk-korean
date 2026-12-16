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
