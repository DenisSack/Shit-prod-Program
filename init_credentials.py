"""
Initialize demo credentials (username + password_hash) for existing users.

Usage (PowerShell, from project folder):
  python init_credentials.py

It uses DB_* variables from .env (or your environment).
"""

from __future__ import annotations

import os

import mysql.connector
from werkzeug.security import generate_password_hash


def main() -> None:
    cfg = {
        "host": os.getenv("DB_HOST", "127.0.0.1"),
        "port": int(os.getenv("DB_PORT", "3306")),
        "user": os.getenv("DB_USER", "root"),
        "password": os.getenv("DB_PASSWORD", ""),
        "database": os.getenv("DB_NAME", "shift_tickets"),
    }

    # Demo credentials you asked for
    demo = {
        "admin": "Admin@123",
        "night": "Night@123",
        "day": "Day@123",
    }

    conn = mysql.connector.connect(**cfg)
    try:
        cur = conn.cursor()
        for username, pwd in demo.items():
            pwd_hash = generate_password_hash(pwd)
            cur.execute(
                """
                UPDATE users
                SET password_hash=%s
                WHERE username=%s AND (password_hash IS NULL OR password_hash='')
                """,
                (pwd_hash, username),
            )
        conn.commit()
        print("OK. Demo credentials initialized (only when password_hash was empty).")
        print("admin / Admin@123")
        print("night / Night@123")
        print("day   / Day@123")
    finally:
        conn.close()


if __name__ == "__main__":
    # Load .env if python-dotenv is installed
    try:
        from dotenv import load_dotenv  # type: ignore

        load_dotenv()
    except Exception:
        pass
    main()

