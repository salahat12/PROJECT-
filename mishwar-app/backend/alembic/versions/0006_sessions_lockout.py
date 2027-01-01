"""Sessions that end after 30 days without use (NFR-07), log-in lock (UC-03 3a), and an index
for deleting old ride positions (NFR-11).

revoked_tokens is replaced by sessions. Everyone logs in again once after this migration.

Revision ID: 0006
Revises: 0005
Create Date: 2027-01-01
"""
import sqlalchemy as sa
from alembic import op

revision = "0006"
down_revision = "0005"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "sessions",
        sa.Column("jti", sa.String(64), primary_key=True),
        sa.Column("user_id", sa.BigInteger(), sa.ForeignKey("users.user_id"), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("last_used_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_sessions_user_id", "sessions", ["user_id"])
    op.create_index("ix_sessions_last_used_at", "sessions", ["last_used_at"])
    op.create_table(
        "login_attempts",
        sa.Column("attempt_id", sa.BigInteger(), primary_key=True),
        sa.Column("phone", sa.String(20), nullable=False),
        sa.Column("attempted_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_login_attempts_phone", "login_attempts", ["phone", "attempted_at"])
    op.create_index("ix_login_attempts_attempted_at", "login_attempts", ["attempted_at"])
    op.create_index("ix_ride_locations_recorded_at", "ride_locations", ["recorded_at"])
    op.drop_table("revoked_tokens")


def downgrade() -> None:
    op.create_table(
        "revoked_tokens",
        sa.Column("jti", sa.String(64), primary_key=True),
        sa.Column("user_id", sa.BigInteger(), sa.ForeignKey("users.user_id"), nullable=False),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.drop_index("ix_ride_locations_recorded_at", "ride_locations")
    op.drop_table("login_attempts")
    op.drop_table("sessions")
