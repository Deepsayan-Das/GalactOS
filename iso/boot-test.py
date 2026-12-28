"""Boot offline. Only --install attaches a disk, always an empty temporary image."""
import argparse
import json
import os
from pathlib import Path
import re
import select
import sys
import tempfile
import secrets
import subprocess
import time


def boot(iso, firmware, memory, accel, install=False):
    args = ["qemu-system-x86_64", "-accel", accel, "-m", str(memory), "-smp", "2",
            "-no-reboot", "-display", "none", "-nic", "none", "-monitor", "none",
            "-serial", "stdio", "-boot", "d", "-cdrom", str(iso)]
    if firmware == "uefi":
        args += ["-drive", "if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd"]
    scratch = tempfile.TemporaryDirectory()
    if install:
        disk = Path(scratch.name) / "blank.raw"
        with disk.open("xb") as f:
            f.truncate(20 * 1024**3)
        args += ["-drive", f"file={disk},format=raw,if=virtio"]
    started = time.monotonic()
    vm = subprocess.Popen(args, stdin=subprocess.PIPE, stdout=subprocess.PIPE)
    buf = bytearray()
    def note(text):
        print(f"{firmware} +{time.monotonic()-started:.1f}s {text}", file=sys.stderr, flush=True)

    def send(data):
        vm.stdin.write(data)
        vm.stdin.flush()

    def wait(pattern, timeout):
        end = time.monotonic() + timeout
        while True:
            match = re.search(pattern, buf)
            if match:
                found = bytes(buf[:match.end()])
                del buf[:match.end()]
                return found
            if time.monotonic() > end or vm.poll() is not None:
                raise RuntimeError(f"{firmware}: waiting for {pattern!r}: {bytes(buf[-550:])!r}")
            if select.select([vm.stdout], [], [], 1)[0]:
                buf.extend(os.read(vm.stdout.fileno(), 8192))
                if len(buf) > 131072:
                    del buf[:-65536]

    try:
        wait(rb"GalactOS Live", 120)
        note("GRUB menu")
        time.sleep(.4)
        send(b"\x1b[B")
        time.sleep(.35)
        send(b"\r")
        wait(rb"login: ", 300)
        note("serial login")
        login = time.monotonic() - started
        send(b"galactos\r")
        wait(rb"Password:", 20)
        time.sleep(.3)
        send(b"galactos\r")
        wait(rb"[$#] ", 90)
        # Avoid accepting command echo as a success marker.
        send(b"stty -echo; echo VM_IS_''READY\r")
        wait(rb"VM_IS_READY", 20)
        note("logged in")
        send(b"for i in $(seq 1 60); do systemctl is-active --quiet lightdm && systemctl is-active --quiet graphical.target && break; sleep 1; done; "
             b"galactos-metrics; echo METRICS_END\r")
        data = wait(rb"METRICS_END", 120)
        found = re.search(rb'\{[^\r\n]*"kernel"[^\r\n]*\}', data)
        if not found:
            raise RuntimeError(data[-1200:])
        metrics = json.loads(found.group())
        if not metrics.get("graphical.target_active_s") or not metrics.get("lightdm.service_active_s") or not metrics["live"]:
            raise RuntimeError(f"Desktop or live medium unavailable: {metrics}")
        note("desktop services active")
        send(b"galactos-check && echo CHECK_OK || echo CHECK_FAILED\r")
        result = wait(rb"CHECK_(?:OK|FAILED)", 240)
        if b"CHECK_OK" not in result:
            raise RuntimeError(result[-1200:])
        note("developer checks passed")
        if install:
            print(json.dumps(metrics), file=sys.stderr, flush=True)
            before = time.monotonic()
            password = secrets.token_hex(16).encode()
            note("starting installer")
            send(b"echo galactos | sudo -S -v && sudo -n /usr/local/bin/galactos-install || echo INSTALL_''FAILED\r")
            menu = wait(rb"Install to which disk.*?: |INSTALL_FAILED", 90)
            choice = re.search(rb"(\d+)\)\s+/dev/vda\s", menu)
            if not choice or b"INSTALL_FAILED" in menu:
                raise RuntimeError(menu[-900:])
            send(choice[1] + b"\r")
            for pattern, answer in [
                (rb"Type the disk name \(vda\) to confirm: ", b"vda"),
                (rb"Computer name .*?: ", b"galactos-test"),
                (rb"Username: ", b"testuser"),
                (rb"Password: ", password),
                (rb"Repeat password: ", password),
            ]:
                reply = wait(pattern + b"|INSTALL_FAILED", 90)
                if b"INSTALL_FAILED" in reply:
                    raise RuntimeError(reply[-1000:])
                note(pattern.decode())
                send(answer + b"\r")
            for marker in (b"PARTITIONING", b"COPYING THE SYSTEM", b"CREATING YOUR ACCOUNT",
                           b"INSTALLING THE BOOTLOADER", b"Reboot now"):
                log = wait(marker + b"|INSTALL_FAILED", 3600)
                if b"INSTALL_FAILED" in log:
                    raise RuntimeError(log[-800:])
                note(marker.decode())
            send(b"n\r")
            metrics["install_s"] = round(time.monotonic() - before, 2)
            # sudo forwards queued input to the installer's pseudo-terminal until
            # it exits. Wait for the actual shell before sending the next command.
            wait(rb"galactos@galactos:[^\r\n]*\$ ", 90)
            send(b"echo SHELL_''READY\r")
            wait(rb"SHELL_READY", 20)
            send(b"echo galactos | sudo -S -v && sudo -n sh -ec '"
                 b"sync; t=$(mktemp -d); "
                 b"checkmount() { src=$(findmnt -rn -S $1 -o TARGET | head -1); "
                 b"if test -n \"$src\"; then mount -o bind,ro \"$src\" $2; "
                 b"else mount -o ro $1 $2 || mount $1 $2; fi; }; "
                 b"checkmount /dev/vda3 $t; checkmount /dev/vda2 $t/boot/efi; "
                 b"test -s $t/boot/efi/EFI/BOOT/BOOTX64.EFI; "
                 b"grep -q vmlinuz $t/boot/grub/grub.cfg; "
                 b"grep -q ^testuser: $t/etc/passwd; test -s $t/etc/fstab; "
                 b"cmp /usr/bin/nova $t/usr/bin/nova; "
                 b"cmp /opt/orbit/repl.py $t/opt/orbit/repl.py; "
                 b"umount $t/boot/efi; umount $t' && echo DISK_OK || echo DISK_FAILED\r")
            result = wait(rb"DISK_(?:OK|FAILED)", 240)
            if b"DISK_OK" not in result:
                raise RuntimeError(result[-900:])
            metrics["installed_files"] = "verified"
        return dict(metrics, firmware=firmware, accelerator=accel, vm_ram_mib=memory,
                    wall_to_serial_login_s=round(login, 2), developer_checks="passed")
    finally:
        vm.terminate()
        try:
            vm.wait(8)
        except subprocess.TimeoutExpired:
            vm.kill()
            vm.wait()
        if install and sys.exc_info()[0] and os.getenv("GALACTOS_KEEP_FAILED_DISK"):
            saved = Path(tempfile.mkdtemp()) / "failed.raw"
            disk.rename(saved)
            note(f"saved failed installation at {saved}")
        scratch.cleanup()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("iso", type=Path)
    parser.add_argument("firmware", choices=["bios", "uefi"])
    parser.add_argument("--memory", type=int, default=1536)
    parser.add_argument("--install", action="store_true")
    parser.add_argument("--accel", default="kvm" if os.access("/dev/kvm", os.W_OK) else "tcg")
    options = parser.parse_args()
    print(json.dumps(boot(**vars(options)), indent=2))
