#!/usr/bin/env python3
"""Validate an actual AREDN APK and IPK pair before publishing."""
import argparse
import io
import struct
import tarfile

p = argparse.ArgumentParser()
p.add_argument("architecture", choices=("mips", "armv7"))
p.add_argument("apk")
p.add_argument("ipk")
a = p.parse_args()
machine, ipk_arch = (8, "mips_24kc") if a.architecture == "mips" else (40, "arm_cortex-a7_neon-vfpv4")
required = {"/etc/crow.conf", "/etc/crow.conf.override", "/usr/local/crow/crow.conf", "/usr/local/crow/crow.conf.override"}

def payload(t):
    files = {m.name.removeprefix("./"): t.extractfile(m).read() for m in t if m.isfile()}
    elf = files["usr/local/crow/crow-rawtty"]
    assert elf[:4] == b"\x7fELF"
    assert struct.unpack((">" if elf[5] == 2 else "<") + "H", elf[18:20])[0] == machine
    assert required <= set(files["etc/arednsysupgrade.d/crow.conf"].decode().splitlines())
    assert not any(b"CROW_TEST_HOOKS" in data for name, data in files.items() if name.endswith(".uc"))
    return files

with tarfile.open(a.apk, ignore_zeros=True) as t:
    apk = payload(t)
    assert f"arch = {ipk_arch}\n" in apk[".PKGINFO"].decode()
    assert b"crow.conf.pre-upgrade" in apk[".pre-upgrade"]
    assert b"crow.conf.pre-upgrade" in apk[".post-upgrade"]
with tarfile.open(a.ipk) as t:
    with tarfile.open(fileobj=io.BytesIO(t.extractfile("control.tar.gz").read())) as c:
        assert f"Architecture: {ipk_arch}\n" in c.extractfile("./control").read().decode()
        assert b"/usr/local/crow/crow.conf" in c.extractfile("./conffiles").read()
    with tarfile.open(fileobj=io.BytesIO(t.extractfile("data.tar.gz").read())) as d:
        ipk = payload(d)
for name, data in ipk.items():
    assert apk[name] == data, f"APK/IPK payload mismatch: {name}"
print(f"PASS: {a.architecture} APK/IPK architecture, preservation, release payload, and parity")
