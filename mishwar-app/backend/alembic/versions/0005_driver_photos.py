"""Photos of a driver application (FR-02). Images are kept in the database, not as public files.

drivers.license_photo_url is dropped: it was never filled by the app, and it accepted any link.

Revision ID: 0005
Revises: 0004
Create Date: 2026-12-25
"""
import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision = "0005"
down_revision = "0004"
branch_labels = None
depends_on = None

KIND = postgresql.ENUM("personal", "national_id", "license", name="driver_photo_kind", create_type=False)


def upgrade() -> None:
    KIND.create(op.get_bind(), checkfirst=True)
    op.create_table(
        "driver_photos",
        sa.Column("driver_id", sa.BigInteger(), sa.ForeignKey("drivers.driver_id"), nullable=False),
        sa.Column("kind", KIND, nullable=False),
        sa.Column("image", sa.LargeBinary(), nullable=False),
        sa.Column("uploaded_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.PrimaryKeyConstraint("driver_id", "kind"),
    )
    op.drop_column("drivers", "license_photo_url")


def downgrade() -> None:
    op.add_column("drivers", sa.Column("license_photo_url", sa.String(500), nullable=True))
    op.drop_table("driver_photos")
    KIND.drop(op.get_bind(), checkfirst=True)
