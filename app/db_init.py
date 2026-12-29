"""Create tables and wait for the DB. Runs as a Kubernetes Job in the labs."""
import sys
import time

from sqlalchemy import text

from app import database


def main() -> int:
    for attempt in range(30):
        try:
            with database.engine.connect() as conn:
                conn.execute(text("SELECT 1"))
            database.init_db()
            print("db-init: tables created")
            return 0
        except Exception as exc:
            print(f"db-init: attempt {attempt + 1} waiting for database ({exc})")
            time.sleep(2)
    print("db-init: database never became ready")
    return 1


if __name__ == "__main__":
    sys.exit(main())
