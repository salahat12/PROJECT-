"""Identity tables: users, drivers, vehicle types, vehicles, account actions, revoked tokens.

Revision ID: 0001
Revises:
Create Date: 2026-12-12
"""
import geoalchemy2
import sqlalchemy as sa

from alembic import op

revision = "0001"
down_revision = None
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.execute("CREATE EXTENSION IF NOT EXISTS postgis")

    op.create_table('users',
    sa.Column('user_id', sa.BigInteger(), nullable=False),
    sa.Column('full_name', sa.String(length=100), nullable=False),
    sa.Column('phone', sa.String(length=20), nullable=False),
    sa.Column('password_hash', sa.String(length=255), nullable=False),
    sa.Column('photo_url', sa.String(length=500), nullable=True),
    sa.Column('role', sa.Enum('passenger', 'driver', 'admin', name='user_role'), nullable=False),
    sa.Column('status', sa.Enum('active', 'suspended', 'blocked', name='user_status'), nullable=False),
    sa.Column('avg_rating', sa.Numeric(precision=3, scale=2), nullable=True),
    sa.Column('rating_count', sa.Integer(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.PrimaryKeyConstraint('user_id')
    )
    op.create_index(op.f('ix_users_phone'), 'users', ['phone'], unique=True)
    op.create_table('vehicle_types',
    sa.Column('vehicle_type_id', sa.Integer(), nullable=False),
    sa.Column('name', sa.String(length=50), nullable=False),
    sa.Column('seats', sa.Integer(), nullable=False),
    sa.Column('price_factor', sa.Numeric(precision=4, scale=2), nullable=False),
    sa.Column('is_active', sa.Boolean(), nullable=False),
    sa.CheckConstraint('price_factor > 0', name='ck_vehicle_types_factor_positive'),
    sa.PrimaryKeyConstraint('vehicle_type_id'),
    sa.UniqueConstraint('name')
    )
    op.create_table('account_actions',
    sa.Column('action_id', sa.BigInteger(), nullable=False),
    sa.Column('target_user_id', sa.BigInteger(), nullable=False),
    sa.Column('admin_id', sa.BigInteger(), nullable=False),
    sa.Column('action', sa.Enum('warning', 'suspension', 'block', 'lift', name='account_action'), nullable=False),
    sa.Column('reason', sa.Text(), nullable=False),
    sa.Column('start_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('end_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.ForeignKeyConstraint(['admin_id'], ['users.user_id'], ),
    sa.ForeignKeyConstraint(['target_user_id'], ['users.user_id'], ),
    sa.PrimaryKeyConstraint('action_id')
    )
    op.create_index(op.f('ix_account_actions_target_user_id'), 'account_actions', ['target_user_id'], unique=False)
    op.create_table('drivers',
    sa.Column('driver_id', sa.BigInteger(), nullable=False),
    sa.Column('national_id', sa.String(length=20), nullable=False),
    sa.Column('license_number', sa.String(length=30), nullable=False),
    sa.Column('license_photo_url', sa.String(length=500), nullable=True),
    sa.Column('license_expiry', sa.Date(), nullable=False),
    sa.Column('verification_status', sa.Enum('pending', 'approved', 'rejected', name='verification_status'), nullable=False),
    sa.Column('verified_by', sa.BigInteger(), nullable=True),
    sa.Column('verified_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('rejection_reason', sa.Text(), nullable=True),
    sa.Column('is_online', sa.Boolean(), nullable=False),
    sa.Column('current_location', geoalchemy2.types.Geography(geometry_type='POINT', srid=4326, spatial_index=False), nullable=True),
    sa.Column('location_updated_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('last_offer_at', sa.DateTime(timezone=True), nullable=True),
    sa.ForeignKeyConstraint(['driver_id'], ['users.user_id'], ),
    sa.ForeignKeyConstraint(['verified_by'], ['users.user_id'], ),
    sa.PrimaryKeyConstraint('driver_id'),
    sa.UniqueConstraint('national_id')
    )
    op.create_index('idx_drivers_current_location', 'drivers', ['current_location'], unique=False, postgresql_using='gist')
    op.create_table('revoked_tokens',
    sa.Column('jti', sa.String(length=64), nullable=False),
    sa.Column('user_id', sa.BigInteger(), nullable=False),
    sa.Column('expires_at', sa.DateTime(timezone=True), nullable=False),
    sa.ForeignKeyConstraint(['user_id'], ['users.user_id'], ),
    sa.PrimaryKeyConstraint('jti')
    )
    op.create_table('vehicles',
    sa.Column('vehicle_id', sa.BigInteger(), nullable=False),
    sa.Column('driver_id', sa.BigInteger(), nullable=False),
    sa.Column('vehicle_type_id', sa.Integer(), nullable=False),
    sa.Column('plate_number', sa.String(length=20), nullable=False),
    sa.Column('make_model', sa.String(length=80), nullable=False),
    sa.Column('color', sa.String(length=30), nullable=True),
    sa.ForeignKeyConstraint(['driver_id'], ['drivers.driver_id'], ),
    sa.ForeignKeyConstraint(['vehicle_type_id'], ['vehicle_types.vehicle_type_id'], ),
    sa.PrimaryKeyConstraint('vehicle_id'),
    sa.UniqueConstraint('driver_id'),
    sa.UniqueConstraint('plate_number')
    )

    # Build Step 1 vehicle types (FR-99): Car 4 factor 1.0 and Comfort Car 4 factor 1.3.
    vehicle_types = sa.table("vehicle_types", sa.column("vehicle_type_id", sa.Integer),
                             sa.column("name", sa.String), sa.column("seats", sa.Integer),
                             sa.column("price_factor", sa.Numeric), sa.column("is_active", sa.Boolean))
    op.bulk_insert(vehicle_types, [
        {"vehicle_type_id": 1, "name": "Car 4", "seats": 4, "price_factor": 1.0, "is_active": True},
        {"vehicle_type_id": 2, "name": "Comfort Car 4", "seats": 4, "price_factor": 1.3,
         "is_active": True},
    ])
    op.execute("SELECT setval(pg_get_serial_sequence('vehicle_types', 'vehicle_type_id'), 2)")


def downgrade() -> None:
    op.drop_table("vehicles")
    op.drop_table("revoked_tokens")
    op.drop_index("idx_drivers_current_location", table_name="drivers", postgresql_using="gist")
    op.drop_table("drivers")
    op.drop_index(op.f("ix_account_actions_target_user_id"), table_name="account_actions")
    op.drop_table("account_actions")
    op.drop_table("vehicle_types")
    op.drop_index(op.f("ix_users_phone"), table_name="users")
    op.drop_table("users")
    for enum_name in ("account_action", "verification_status", "user_status", "user_role"):
        op.execute(f"DROP TYPE IF EXISTS {enum_name}")
