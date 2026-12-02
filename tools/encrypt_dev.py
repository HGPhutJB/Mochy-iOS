#!/usr/bin/env python3
"""Mã hóa gói cập nhật của kênh dev: dist/update.json + dist/update.json.sig -> dist/update.enc.

Định dạng: "MCH1" | salt(16) | iv(16) | AES-256-CBC(PKCS7) | HMAC-SHA256(32) trên toàn bộ phần trước.
Khóa: PBKDF2-HMAC-SHA256(mật khẩu, salt, 200000 vòng, 64 byte) = khóa AES (32) + khóa HMAC (32).
Mật khẩu lấy từ biến môi trường DEV_PASSWORD (GitHub Secret), không bao giờ in ra log.
"""
import base64
import hashlib
import hmac
import json
import os
import subprocess
import sys


def main():
    password = os.environ.get("DEV_PASSWORD", "")
    if not password:
        sys.exit("DEV_PASSWORD chưa được đặt")
    manifest = open("dist/update.json", "rb").read()
    # Chữ ký ECDSA có thì đưa vào gói; chưa đặt khóa ký thì để trống (mật khẩu + HMAC vẫn bảo vệ gói).
    sig = open("dist/update.json.sig", "rb").read() if os.path.exists("dist/update.json.sig") else b""
    plain = json.dumps({
        "manifest": base64.b64encode(manifest).decode(),
        "sig": base64.b64encode(sig).decode(),
    }).encode()
    salt, iv = os.urandom(16), os.urandom(16)
    keys = hashlib.pbkdf2_hmac("sha256", password.encode(), salt, 200000, 64)
    enc_key, mac_key = keys[:32], keys[32:]
    ct = subprocess.run(
        ["openssl", "enc", "-aes-256-cbc", "-K", enc_key.hex(), "-iv", iv.hex()],
        input=plain, capture_output=True, check=True).stdout
    body = b"MCH1" + salt + iv + ct
    mac = hmac.new(mac_key, body, hashlib.sha256).digest()
    with open("dist/update.enc", "wb") as f:
        f.write(body + mac)
    print("update.enc: %d bytes" % (len(body) + 32))


if __name__ == "__main__":
    main()
