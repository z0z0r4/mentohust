#!/usr/bin/env python3
"""
End-to-end interactive foreground PTY test for MentoHUST.
Verifies:
1. Interactive prompts without trailing newline flush immediately (no hang after NIC selection on musl/glibc/macOS).
2. Password input disables terminal ECHO and restores termios cleanly.
3. Configuration file is saved accurately from interactive wizard input.
4. Non-TTY stdin (e.g. systemd/procd with missing credentials) fails fast instead of hanging.
"""
import os
import pty
import select
import subprocess
import sys
import tempfile
import time


def read_until(master_fd, needle: str, buf: bytearray, timeout: float = 8.0) -> str:
    deadline = time.time() + timeout
    needle_b = needle.encode("utf-8")
    while time.time() < deadline:
        if needle_b in buf:
            return buf.decode("utf-8", errors="replace")
        r, _, _ = select.select([master_fd], [], [], 0.2)
        if master_fd in r:
            try:
                chunk = os.read(master_fd, 4096)
            except OSError:
                break
            if not chunk:
                break
            buf.extend(chunk)
    text = buf.decode("utf-8", errors="replace")
    raise TimeoutError(f"Timed out waiting for {needle!r}. Output so far:\n{text}")


def drain_eof(master_fd, buf: bytearray, timeout: float = 5.0) -> str:
    deadline = time.time() + timeout
    while time.time() < deadline:
        r, _, _ = select.select([master_fd], [], [], 0.2)
        if master_fd in r:
            try:
                chunk = os.read(master_fd, 4096)
            except OSError:
                break
            if not chunk:
                break
            buf.extend(chunk)
    return buf.decode("utf-8", errors="replace")


def run_pty_wizard(cmd_prefix, test_nic_discovery: bool):
    with tempfile.TemporaryDirectory() as tmp:
        cfg_path = os.path.join(tmp, "mentohust.conf")
        pid_path = os.path.join(tmp, "mentohust.pid")

        args = list(cmd_prefix) + ["--config", cfg_path, "--pid-file", pid_path, "-w"]
        if not test_nic_discovery:
            args += ["-n", "eth99"]

        master_fd, slave_fd = pty.openpty()
        proc = subprocess.Popen(
            args,
            stdin=slave_fd,
            stdout=slave_fd,
            stderr=slave_fd,
            close_fds=True,
        )
        os.close(slave_fd)

        buf = bytearray()
        try:
            if test_nic_discovery:
                # Wait for either multi-NIC prompt or auto-selected single NIC -> username prompt
                deadline = time.time() + 8.0
                while time.time() < deadline:
                    text = buf.decode("utf-8", errors="replace")
                    if "请选择网卡" in text:
                        os.write(master_fd, b"1\n")
                        break
                    if "请输入用户名:" in text or "找不到网卡" in text or "打开libpcap失败" in text:
                        break
                    r, _, _ = select.select([master_fd], [], [], 0.2)
                    if master_fd in r:
                        chunk = os.read(master_fd, 4096)
                        if not chunk:
                            break
                        buf.extend(chunk)

                cur_text = buf.decode("utf-8", errors="replace")
                if "找不到网卡" in cur_text:
                    print("[pty_test] No non-loopback NIC in container; skipping NIC discovery case.")
                    proc.wait(timeout=5)
                    return

            read_until(master_fd, "请输入用户名:", buf)
            os.write(master_fd, b"20252131031\n")

            read_until(master_fd, "请输入密码:", buf)
            secret = "MyPtySecretPass42"
            os.write(master_fd, (secret + "\n").encode("utf-8"))

            read_until(master_fd, "请输入服务名", buf)
            os.write(master_fd, b"students\n")

            read_until(master_fd, "请选择组播地址", buf)
            os.write(master_fd, b"1\n")

            read_until(master_fd, "请选择DHCP方式", buf)
            os.write(master_fd, b"2\n")

            full_out = drain_eof(master_fd, buf, timeout=5.0)
            proc.wait(timeout=5)
        finally:
            os.close(master_fd)
            if proc.poll() is None:
                proc.kill()

        # Verify password was NOT echoed to terminal
        if secret in full_out:
            raise AssertionError(f"SECURITY FAIL: Password was echoed to PTY!\n{full_out}")

        assert "** 用户名:\t20252131031" in full_out, full_out
        assert "** 服务名:\tstudents" in full_out, full_out
        assert "** 组播地址:\t锐捷" in full_out, full_out
        assert "** DHCP方式:\t认证后" in full_out, full_out
        assert os.path.isfile(cfg_path), f"Config file not saved! Output:\n{full_out}"

        with open(cfg_path, "r", encoding="utf-8", errors="replace") as f:
            cfg_text = f.read()
        assert "Username=20252131031" in cfg_text, cfg_text
        assert "ServiceName=students" in cfg_text, cfg_text
        assert "StartMode=1" in cfg_text, cfg_text
        assert "DhcpMode=2" in cfg_text, cfg_text
        print(f"[pty_test] Wizard passed (nic_discovery={test_nic_discovery})!")


def run_non_tty_failfast(cmd_prefix):
    with tempfile.TemporaryDirectory() as tmp:
        cfg_path = os.path.join(tmp, "missing.conf")
        pid_path = os.path.join(tmp, "mentohust.pid")
        res = subprocess.run(
            list(cmd_prefix) + ["--config", cfg_path, "--pid-file", pid_path, "-n", "eth99"],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            timeout=5,
            text=True,
        )
        assert res.returncode != 0, f"Expected non-zero return code, got 0:\n{res.stdout}"
        assert "非交互式终端" in res.stdout or "打开libpcap失败" in res.stdout, res.stdout
        print("[pty_test] Non-TTY fail-fast check passed!")


def main():
    args = sys.argv[1:]
    discover = False
    if "--with-nic-discovery" in args:
        discover = True
        args.remove("--with-nic-discovery")
    if not args:
        print(f"Usage: {sys.argv[0]} [--with-nic-discovery] <mentohust_cmd...>", file=sys.stderr)
        sys.exit(2)

    # First check if libpcap is available (for dyload builds on hosts without libpcap.so)
    probe = subprocess.run(
        args + ["--config", "/nonexistent", "-n", "eth99"],
        stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        timeout=5,
        text=True,
    )
    if "打开libpcap失败" in probe.stdout:
        print("[pty_test] libpcap.so not installed on this host (dyload mode); skipping PTY wizard.")
        return

    run_non_tty_failfast(args)
    run_pty_wizard(args, test_nic_discovery=False)
    if discover:
        run_pty_wizard(args, test_nic_discovery=True)


if __name__ == "__main__":
    main()
