import io
import os
from pathlib import Path
import subprocess
import tarfile
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class BuilderTests(unittest.TestCase):
    def run_script(self, path, *args, **kwargs):
        return subprocess.run(['bash', str(ROOT / path), *map(str, args)],
                              text=True, capture_output=True, **kwargs)

    def test_archive_import_contract(self):
        # Removing the config prefix or dereferencing symlinks breaks Droidspaces import.
        with tempfile.TemporaryDirectory() as tmp:
            src, out = Path(tmp) / 'root.tar', Path(tmp) / 'root.tar.xz'
            with tarfile.open(src, 'w') as tar:
                info = tarfile.TarInfo('etc/example')
                info.size, info.uid, info.gid = 5, 1000, 1000
                tar.addfile(info, io.BytesIO(b'hello'))
                link = tarfile.TarInfo('bin')
                link.type, link.linkname = tarfile.SYMTYPE, 'usr/bin'
                tar.addfile(link)
            result = self.run_script('scripts/package-rootfs.sh', src, out)
            self.assertEqual(result.returncode, 0, result.stderr)
            raw = subprocess.check_output(['xz', '-dc', str(out)])
            self.assertEqual(raw[:100].rstrip(b'\0'), b'container.config')
            with tarfile.open(out, 'r:xz') as tar:
                config = tar.extractfile('container.config').read().decode()
                self.assertIn('enable_anland=0\n', config)
                self.assertIn('enable_termux_x11=0\n', config)
                self.assertEqual(tar.getmember('etc/example').uid, 1000)
                self.assertEqual(tar.getmember('bin').linkname, 'usr/bin')
                self.assertEqual(tar.extractfile('etc/example').read(), b'hello')

    def test_existing_archive_not_overwritten(self):
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / 'exists.tar.xz'
            out.write_text('keep')
            result = self.run_script('scripts/package-rootfs.sh', '/missing', out)
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(out.read_text(), 'keep')

    def test_compression_failure_does_not_publish_archive(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            src, out = folder / 'root.tar', folder / 'out.tar.xz'
            with tarfile.open(src, 'w'):
                pass
            fake = folder / 'xz'
            fake.write_text('#!/bin/sh\nprintf partial\nexit 7\n')
            fake.chmod(0o755)
            result = self.run_script('scripts/package-rootfs.sh', src, out,
                                     env={**os.environ, 'PATH': f'{folder}:{os.environ["PATH"]}'})
            self.assertNotEqual(result.returncode, 0)
            self.assertFalse(out.exists())
            self.assertTrue(src.exists())
            self.assertEqual(list(folder.glob('*.tmp.*')), [])

    def test_corrupt_tar_does_not_publish_archive(self):
        with tempfile.TemporaryDirectory() as tmp:
            src, out = Path(tmp) / 'bad.tar', Path(tmp) / 'out.tar.xz'
            src.write_text('not a tar archive')
            result = self.run_script('scripts/package-rootfs.sh', src, out)
            self.assertNotEqual(result.returncode, 0)
            self.assertFalse(out.exists())

    def test_duplicate_import_config_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            src, out = Path(tmp) / 'root.tar', Path(tmp) / 'out.tar.xz'
            with tarfile.open(src, 'w') as tar:
                tar.addfile(tarfile.TarInfo('container.config'))
            result = self.run_script('scripts/package-rootfs.sh', src, out)
            self.assertNotEqual(result.returncode, 0)
            self.assertFalse(out.exists())

    def test_unknown_profile_rejected_before_build(self):
        result = self.run_script('build.sh', '--profile', 'gnome')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Invalid profile', result.stderr)

    def test_anland_archive_enables_host_runtime_mount(self):
        with tempfile.TemporaryDirectory() as tmp:
            src, out = Path(tmp) / 'root.tar', Path(tmp) / 'root.tar.xz'
            with tarfile.open(src, 'w'):
                pass
            result = self.run_script('scripts/package-rootfs.sh', src, out, 'anland6', 'kgsl')
            self.assertEqual(result.returncode, 0, result.stderr)
            with tarfile.open(out, 'r:xz') as tar:
                config = tar.extractfile('container.config').read().decode()
                self.assertIn('enable_anland=1\n', config)
                self.assertIn('enable_gpu_mode=1\n', config)
                self.assertIn('bind_mounts=/data/local/tmp/awl:/run/anland\n', config)

    def test_invalid_version_rejected_before_build(self):
        result = self.run_script('build.sh', '--version', '../../escape')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Invalid version', result.stderr)

    def test_headless_refuses_root(self):
        with tempfile.TemporaryDirectory() as tmp:
            fake = Path(tmp) / 'id'
            fake.write_text('#!/bin/sh\necho 0\n')
            fake.chmod(0o755)
            result = self.run_script('scripts/cutefish-headless',
                                     env={**os.environ, 'PATH': f'{tmp}:{os.environ["PATH"]}'})
            self.assertNotEqual(result.returncode, 0)
            self.assertIn('regular user', result.stderr)


if __name__ == '__main__':
    unittest.main()
