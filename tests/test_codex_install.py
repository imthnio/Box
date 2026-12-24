"""菜单 11 离线回归。伪终端驱动真实交互，只在临时 HOME 中模拟下载和安装。"""
import json
import os
from pathlib import Path
import pty
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
HARNESS = r'''
source ./install.sh
user_home_dir() { echo "$HOME"; }
codex_bin_candidates() {
    for f in "$HOME/broken/codex" "$HOME/.local/bin/codex"; do
        if [ -x "$f" ]; then echo "$f"; fi
    done
}
codex_find_tool() {
    if [ "$CASE" = npm ] && [ "$3" = npm ]; then echo "$HOME/npm"; fi
}
codex_install_from_github() { echo github >> "$HOME/log"; return 1; }
curl() {
    echo download >> "$HOME/log"
    while [ "$#" -gt 0 ] && [ "$1" != -o ]; do shift; done
    [ "$3" = https://chatgpt.com/codex/install.sh ] || return 1
    cp "$HOME/installer" "$2"
    [ "$CASE" != offline ] && [ "$CASE" != update ]
}
configure_codex_cli
'''
INSTALLER = r'''#!/bin/sh
set -eu
[ "$CODEX_NON_INTERACTIVE" = 1 ]
[ "$CODEX_HOME" = "$HOME/.codex" ]
[ "$CODEX_INSTALL_DIR" = "$HOME/.local/bin" ]
echo standalone >> "$HOME/log"
mkdir -p "$CODEX_INSTALL_DIR"
if [ "$CASE" = npm ]; then
    cp "$HOME/broken/codex" "$CODEX_INSTALL_DIR/codex"
else
    cp "$HOME/cli" "$CODEX_INSTALL_DIR/codex"
fi
'''
CLI = r'''#!/bin/sh
case "$*" in
    --version) echo "codex-cli 1.2.3" ;;
    "features list")
        [ -s "$CODEX_HOME/config.toml" ] && [ "$CASE" != badconfig ] ;;
    *) exit 2 ;;
esac
'''


class CodexInstall(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="box codex ")
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.config = self.home / ".codex/config.toml"
        self.install("cli", CLI)
        self.install("installer", INSTALLER)
        self.install("log", "")

    def install(self, name, content):
        path = self.home / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)
        path.chmod(0o755)

    def menu(self, case, update="", success=True, answers="\n\n\n\n3\n\n\n"):
        env = dict(HOME=str(self.home), CASE=case, PATH=os.environ["PATH"])
        master, slave = pty.openpty()
        try:
            os.write(master, ("\n" + update + answers).encode())
            result = subprocess.run(["bash", "-c", HARNESS], cwd=ROOT, env=env,
                                    stdin=slave, stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT, timeout=20)
        finally:
            os.close(slave)
            os.close(master)
        output = result.stdout.decode()
        self.assertEqual(result.returncode, 0 if success else 1, output)
        self.assertEqual("Codex CLI 配置完成" in output, success, output)
        self.log = (self.home / "log").read_text().splitlines()
        return output

    def test_fresh_home(self):
        output = self.menu("fresh")
        self.assertEqual(self.log, ["download", "standalone"])
        self.assertIn("codex-cli 1.2.3", output)
        self.assertIn("/.local/bin/codex login", output)
        self.assertIn(str(self.home / ".local/bin/codex"), self.config.read_text())

    def merge_key(self, original, expected_status):
        self.install(".codex/auth.json", original)
        auth = self.home / ".codex/auth.json"
        result = subprocess.run(
            ["bash", "-c", 'source ./install.sh; codex_merge_auth python3 "$1"', "box", str(auth)],
            cwd=ROOT, input="fixture-value", text=True, capture_output=True, timeout=10,
        )
        self.assertEqual(result.returncode, expected_status, result.stderr)
        self.assertNotIn("fixture-value", result.stdout + result.stderr)
        return auth

    def test_key_merge_preserves_fields_and_permissions(self):
        auth = self.merge_key('{"retained": "yes"}', 0)
        self.assertEqual(json.loads(auth.read_text()), {"retained": "yes", "OPENAI_API_KEY": "fixture-value"})
        self.assertEqual(auth.stat().st_mode & 0o777, 0o600)

    def test_invalid_auth_is_not_replaced(self):
        for raw in ["[1,2]", "{broken"]:
            with self.subTest(raw=raw):
                self.assertEqual(self.merge_key(raw, 1).read_text(), raw)

    def test_missing_model_does_not_shift_provider(self):
        self.install(".codex/config.toml", 'model_provider = "fixture-provider"\n')
        output = self.menu("retry", answers="\n0\n0\n0\n\n\n")
        self.assertIn("当前模型：默认", output)
        self.assertIn("模型提供商：fixture-provider", output)

    def test_retry_after_config_only_install(self):
        self.install(".codex/config.toml", '# existing\nmodel = "local-model"\n')
        output = self.menu("retry", answers="\n0\n0\n0\n\n\n")
        self.assertIn("/.local/bin/codex login", output)
        self.assertIn('model = "local-model"', self.config.read_text())
        self.assertEqual(self.log, ["download", "standalone"])

    def test_broken_launcher_and_npm_fallback(self):
        self.install("broken/codex", "#!/bin/sh\necho 'codex-cli 0.1'\nexit 1\n")
        self.install("node", "#!/bin/sh\necho v22.0.0\n")
        self.install("npm", r'''#!/bin/sh
echo npm >> "$HOME/log"
[ "$3" = --prefix ] && [ "$4" = "$HOME/.local" ] || exit 1
cp "$HOME/cli" "$4/bin/codex"
''')
        self.menu("npm")
        self.assertEqual(self.log, ["download", "standalone", "npm", "npm"])

    def test_offline_preserves_existing_files(self):
        self.install("broken/codex", "#!/bin/sh\necho unrelated\n")
        self.install(".codex/config.toml", "# existing")
        self.install(".codex/auth.json", "{}")
        self.assertIn("已停止配置", self.menu("offline", success=False))
        self.assertEqual(self.log, ["download", "github"])
        self.assertEqual(self.config.read_text(), "# existing")
        self.assertEqual((self.home / ".codex/auth.json").read_text(), "{}")
        self.assertFalse((self.home / ".codex/box-quota.py").exists())

    def test_skip_optional_update(self):
        self.install(".local/bin/codex", CLI)
        self.menu("skip", "n\n")
        self.assertEqual(self.log, [])

    def test_failed_upgrade_keeps_working_cli(self):
        self.install(".codex/packages/standalone/current/bin/codex", CLI)
        link = self.home / ".local/bin/codex"
        link.parent.mkdir(parents=True)
        link.symlink_to(self.home / ".codex/packages/standalone/current/bin/codex")
        self.menu("update", "y\n")
        self.assertEqual(self.log, ["download"])

    def test_config_rejected_by_cli(self):
        self.assertIn("加载配置失败", self.menu("badconfig", success=False))


if __name__ == "__main__":
    unittest.main()
