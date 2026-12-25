"""Prices for the closed pilot, approved by the team leader on 25 Dec 2026: base 5.00, 2.50 per km,
rounding 0.10, no commission. They are estimates without a market source and are not for public use.

Revision ID: 0004
Revises: 0003
Create Date: 2026-12-25
"""
from alembic import op

revision = "0004"
down_revision = "0003"
branch_labels = None
depends_on = None

NOTE = "Closed pilot, approved 25 Dec 2026. Estimates without a market source."


def upgrade() -> None:
    # Only when nobody has set prices yet: an admin's own version must stay the current one.
    op.execute(f"""
        INSERT INTO fare_settings (base_fare, price_per_km, rounding_step, commission_rate, currency, note)
        SELECT 5.00, 2.50, 0.10, 0, 'ILS', '{NOTE}'
        WHERE NOT EXISTS (SELECT 1 FROM fare_settings WHERE created_by IS NOT NULL)""")


def downgrade() -> None:
    op.execute(f"""
        DELETE FROM fare_settings f WHERE note = '{NOTE}'
        AND NOT EXISTS (SELECT 1 FROM rides r WHERE r.fare_settings_id = f.fare_settings_id)""")
