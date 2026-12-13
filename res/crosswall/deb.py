"""The Crosswall package owns its entire payload, including the CLI symlink and unit."""

import shutil
import subprocess
import tempfile
from pathlib import Path


RES = Path(__file__).resolve().parent


def package(bundle, drmtap, version, ko):
    if ko is None:
        raise ValueError('Crosswall needs a fork release number for the source offer')
    tag = f'{version}-ko.{ko}'
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp) / 'pkg'
        app = root / 'usr/share/crosswall-support'
        shutil.copytree(str(bundle), str(app))
        if not (app / 'crosswall-support').is_file() or (app / 'rustdesk').exists():
            raise ValueError('Expected a Crosswall-only Flutter bundle')
        # GitLab can check out files world-writable. The service runs this bundle as root.
        for entry in [app, *app.rglob('*')]:
            entry.chmod(entry.stat().st_mode & 0o755)
        (app / 'crosswall-support').chmod(0o755)
        (root / 'usr/bin').mkdir()
        (root / 'usr/bin/crosswall-support').symlink_to('../share/crosswall-support/crosswall-support')
        (root / 'etc/crosswall-support').mkdir(parents=True)
        (root / 'etc/crosswall-support').chmod(0o755)

        def install(src, dest, mode=0o644):
            path = root / dest
            path.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(str(src), str(path))
            path.chmod(mode)

        lib = Path('usr/lib/crosswall-support')
        install(drmtap, lib / drmtap.name)
        (root / lib / 'libdrmtap.so.0').symlink_to(drmtap.name)
        for directory, suffix in [('usr/lib/systemd/system', 'service'),
                                  ('usr/share/applications', 'desktop'),
                                  ('usr/share/icons/hicolor/scalable/apps', 'svg')]:
            name = f'crosswall-support.{suffix}'
            install(RES / name, Path(directory) / name)

        doc = Path('usr/share/doc/crosswall-support')
        install('LICENCE', doc / 'copyright')
        (root / doc / 'SOURCE').write_text(
            f'Crosswall Support {tag} is a modified, unofficial build of RustDesk.\n'
            'License: GNU AGPL-3.0 (see copyright in this directory).\n'
            f'Corresponding Source: https://github.com/dalsoop/rustdesk-korean/tree/{tag}\n'
            'To include the pinned submodule, run:\n'
            f'git clone --recursive --branch {tag} https://github.com/dalsoop/rustdesk-korean.git\n',
            encoding='utf-8')
        for script in ('postinst', 'prerm', 'postrm'):
            install(RES / script, 'DEBIAN/' + script, 0o755)
        control = (RES / 'control.in').read_text(encoding='utf-8').format(version=version, ko=ko)
        (root / 'DEBIAN/control').write_text(control, encoding='utf-8')
        subprocess.check_call(['dpkg-deb', '--root-owner-group', '--build', str(root),
                               f'crosswall-support-{tag}.deb'])
