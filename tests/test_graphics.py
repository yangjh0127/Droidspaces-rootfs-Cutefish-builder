import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile
import unittest


SCRIPTS = Path(__file__).resolve().parents[1] / "scripts"


class GraphicsTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="cutefish-graphics-")
        self.addCleanup(temporary.cleanup)
        self.directory = Path(temporary.name)
        # A root test runner must still exercise the normal unprivileged launcher.
        self.directory.chmod(0o755)
        self.runtime = self.directory / "runtime"
        self.runtime.mkdir(mode=0o700)
        self.host = self.directory / "anland"
        self.host.mkdir()
        self.host_socket = self.host / "wayland-0"
        self.commands = self.directory / "bin"
        self.commands.mkdir()
        self.env = dict(
            os.environ,
            PATH=f"{self.commands}:/usr/bin:/bin",
            ANLAND_RUNTIME_DIR=str(self.host),
            XDG_RUNTIME_DIR=str(self.runtime),
            WAYLAND_DISPLAY="from-outer-login",
            WAYLAND_SOCKET="99",
            DISPLAY=":92",
            XAUTHORITY="/other-session",
            DBUS_SESSION_BUS_ADDRESS="inherited-bus",
        )
        self.prefix = []
        if os.geteuid() == 0:
            os.chown(self.runtime, 65534, 65534)
            self.prefix = ["setpriv", "--reuid=65534", "--regid=65534", "--clear-groups"]
        self.write_command("cutefish-compositor", "printf '%s\\n' '  --nested-wayland'\n")
        self.write_command(
            "cutefish-session",
            "printf '%s\\n' \"$WAYLAND_DISPLAY\" \"$CUTEFISH_NESTED_WAYLAND\" "
            "\"$CUTEFISH_HOST_DISPLAY\" \"$CUTEFISH_NESTED_FULLSCREEN\" "
            "\"$XDG_SESSION_TYPE\" \"$XDG_CURRENT_DESKTOP\" \"${WAYLAND_SOCKET-unset}\" "
            "\"${DISPLAY-unset}\" \"${XAUTHORITY-unset}\" \"$DBUS_SESSION_BUS_ADDRESS\"\n",
        )

    def write_command(self, name, contents):
        executable = self.commands / name
        executable.write_text(f"#!/bin/bash\nset -eu\n{contents}")
        executable.chmod(0o755)
        return executable

    def listen(self, path):
        listener = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.addCleanup(listener.close)
        listener.bind(str(path))
        listener.listen()
        path.chmod(0o777)
        return listener

    def run_script(self, command, *arguments, prefix=None, **env):
        return subprocess.run(
            [*(self.prefix if prefix is None else prefix), "bash", str(command), *arguments],
            env=self.env | env,
            capture_output=True,
            text=True,
            timeout=15,
            check=False,
        )

    def launcher(self, *arguments, **kwargs):
        return self.run_script(SCRIPTS / "cutefish-anland", *arguments, **kwargs)

    def as_root(self):
        if os.geteuid() == 0:
            return []
        if shutil.which("unshare") is None:
            self.skipTest("unshare is unavailable")
        prefix = ["unshare", "--user", "--map-root-user", "--"]
        check = subprocess.run([*prefix, "true"], capture_output=True, check=False)
        if check.returncode:
            self.skipTest("unprivileged user namespaces are unavailable")
        return prefix

    def test_refuses_root(self):
        result = self.launcher(prefix=self.as_root())
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("regular user", result.stderr)

    def test_missing_host_socket_is_reported(self):
        result = self.launcher()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Anland Wayland socket", result.stderr)
        self.assertIn(str(self.host_socket), result.stderr)

    def test_regular_file_is_not_a_host_socket(self):
        self.host_socket.touch()
        result = self.launcher()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Anland Wayland socket", result.stderr)

    def test_rejects_unsupported_option(self):
        result = self.launcher("--no-drm")
        self.assertEqual(result.returncode, 2)
        self.assertIn("--no-drm", result.stderr)

    def test_socket_option_requires_a_basename(self):
        result = self.launcher("--socket", "../wayland-other")
        self.assertEqual(result.returncode, 2)
        self.assertIn("socket name", result.stderr)

    def test_refuses_non_private_runtime(self):
        self.runtime.chmod(0o755)
        self.listen(self.host_socket)
        result = self.launcher()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("mode 700", result.stderr)

    def test_host_cannot_be_an_inner_socket_or_its_control_path(self):
        for basename in ("wayland-cutefish", "wayland-cutefish-shell.control", "wayland-cutefish.lock"):
            with self.subTest(basename=basename):
                existing = self.runtime / basename
                self.listen(existing)
                result = self.launcher("--host-socket", str(existing))
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("collision", result.stderr)
                self.assertTrue(existing.is_socket())
                existing.unlink()

    def test_rejects_occupied_inner_socket(self):
        self.listen(self.host_socket)
        self.listen(self.runtime / "wayland-cutefish")
        result = self.launcher()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("already exists", result.stderr)

    def test_vanilla_compositor_is_rejected_before_session_start(self):
        self.listen(self.host_socket)
        self.write_command("cutefish-compositor", "printf '%s\\n' '  --no-drm'\n")
        result = self.launcher()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("nested Wayland backend", result.stderr)
        self.assertEqual(result.stdout, "")

    def test_launches_cutefish_session_with_distinct_display_and_private_dbus(self):
        self.listen(self.host_socket)
        result = self.launcher()
        self.assertEqual(result.returncode, 0, result.stderr)
        expected = ["wayland-cutefish", str(self.host_socket), str(self.host_socket), "1",
                    "wayland", "Cutefish", "unset", "unset", "unset"]
        self.assertEqual(result.stdout.splitlines()[:-1], expected)
        self.assertTrue(result.stdout.splitlines()[-1].startswith("unix:"))

    def test_explicit_socket_paths_and_windowed_mode_are_passed_to_session(self):
        other_socket = self.host / "wayland-custom"
        self.listen(other_socket)
        result = self.launcher("--host-socket", str(other_socket), "--socket", "my-desktop", "--windowed")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines()[:4], ["my-desktop", str(other_socket), str(other_socket), "0"])

    def test_doctor_reports_missing_connection_and_keeps_gpu_diagnostics(self):
        result = self.run_script(SCRIPTS / "cutefish-graphics", "doctor")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(str(self.host_socket), result.stderr)
        self.assertIn("/dev/kgsl-3d0", result.stdout)

    def test_mesa_changes_require_container_root(self):
        for action in ("install", "restore"):
            with self.subTest(action=action):
                result = self.run_script(SCRIPTS / "cutefish-graphics", action)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("container root", result.stderr)

    def test_gpu_installer_receives_mesa_only_actions(self):
        prefix = self.as_root()
        graphics = self.commands / "cutefish-graphics"
        source = SCRIPTS / "cutefish-graphics"
        self.assertTrue(source.is_file(), "graphics entry point is missing")
        shutil.copyfile(source, graphics)
        library = self.directory / "lib" / "cutefish-graphics"
        library.mkdir(parents=True)
        installer = library / "install-mesa"
        installer.write_text("#!/bin/bash\nprintf '%s\\n' \"$@\"\n")
        installer.chmod(0o755)

        cases = [("install", ("--2", "--choose-version"), ["--mesa-only", "--2", "--choose-version"]),
                 ("restore", (), ["--mesa-only", "--uninstall"])]
        for action, arguments, expected in cases:
            with self.subTest(action=action):
                result = self.run_script(graphics, action, *arguments, prefix=prefix)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(result.stdout.splitlines(), expected)

    def test_prepare_rejects_an_unverified_download(self):
        self.write_command(
            "curl",
            "while [[ $1 != --output ]]; do shift; done\nprintf 'tampered' > \"$2\"\n",
        )
        result = self.run_script(SCRIPTS / "prepare-graphics.sh", str(self.directory), prefix=[])
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("SHA-256", result.stderr)
        self.assertFalse((self.directory / "usr/local/lib/cutefish-graphics/install-mesa").exists())


if __name__ == "__main__":
    unittest.main()
