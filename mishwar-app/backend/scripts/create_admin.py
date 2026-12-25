"""Create the first administrator account (FR-15: admins are never created by public sign-up).

Usage, from backend/:  python -m scripts.create_admin "Full Name" 0591234567
The password is asked for interactively and is not shown.
"""
import getpass
import sys

from app.db.session import SessionLocal
from app.modules.identity.service import create_admin


def main() -> None:
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    password = getpass.getpass("Password: ")
    if password != getpass.getpass("Repeat password: "):
        sys.exit("Passwords do not match.")
    with SessionLocal() as db:
        user = create_admin(db, sys.argv[1], sys.argv[2], password)
    print(f"Admin created with user_id {user.user_id}.")


if __name__ == "__main__":
    main()
