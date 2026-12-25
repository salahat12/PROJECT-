"""Ride tables (Build Step 2): fare settings, rides, status history, offers, locations, payments.

Revision ID: 0002
Revises: 0001
Create Date: 2026-12-25
"""
import geoalchemy2
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op


revision = '0002'
down_revision = '0001'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table('fare_settings',
    sa.Column('fare_settings_id', sa.Integer(), nullable=False),
    sa.Column('base_fare', sa.Numeric(precision=8, scale=2), nullable=False),
    sa.Column('price_per_km', sa.Numeric(precision=8, scale=2), nullable=False),
    sa.Column('rounding_step', sa.Numeric(precision=6, scale=2), nullable=False),
    sa.Column('commission_rate', sa.Numeric(precision=5, scale=4), nullable=False),
    sa.Column('currency', sa.String(length=3), nullable=False),
    sa.Column('note', sa.Text(), nullable=True),
    sa.Column('created_by', sa.BigInteger(), nullable=True),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.CheckConstraint('base_fare >= 0 AND price_per_km > 0 AND rounding_step > 0', name='ck_fare_settings_positive'),
    sa.CheckConstraint('commission_rate >= 0 AND commission_rate < 1', name='ck_fare_settings_commission'),
    sa.ForeignKeyConstraint(['created_by'], ['users.user_id'], ),
    sa.PrimaryKeyConstraint('fare_settings_id')
    )
    op.create_table('rides',
    sa.Column('ride_id', sa.BigInteger(), nullable=False),
    sa.Column('passenger_id', sa.BigInteger(), nullable=False),
    sa.Column('driver_id', sa.BigInteger(), nullable=True),
    sa.Column('vehicle_type_id', sa.Integer(), nullable=False),
    sa.Column('fare_settings_id', sa.Integer(), nullable=False),
    sa.Column('pickup_point', geoalchemy2.types.Geography(geometry_type='POINT', srid=4326, dimension=2, spatial_index=False, from_text='ST_GeogFromText', name='geography'), nullable=False),
    sa.Column('pickup_address', sa.String(length=255), nullable=True),
    sa.Column('dropoff_point', geoalchemy2.types.Geography(geometry_type='POINT', srid=4326, dimension=2, spatial_index=False, from_text='ST_GeogFromText', name='geography'), nullable=False),
    sa.Column('dropoff_address', sa.String(length=255), nullable=True),
    sa.Column('distance_km', sa.Numeric(precision=7, scale=2), nullable=False),
    sa.Column('quoted_fare', sa.Numeric(precision=8, scale=2), nullable=False),
    sa.Column('locked_fare', sa.Numeric(precision=8, scale=2), nullable=False),
    sa.Column('commission_amount', sa.Numeric(precision=8, scale=2), nullable=True),
    sa.Column('status', sa.Enum('requested', 'searching', 'accepted', 'driver_arrived', 'in_progress', 'completed', 'cancelled', 'no_driver_found', name='ride_status'), nullable=False),
    sa.Column('cancelled_by', sa.Enum('passenger', 'driver', 'system', name='cancelled_by'), nullable=True),
    sa.Column('cancel_reason', sa.Text(), nullable=True),
    sa.Column('requested_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.Column('accepted_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('arrived_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('started_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('completed_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('cancelled_at', sa.DateTime(timezone=True), nullable=True),
    sa.CheckConstraint("driver_id IS NOT NULL OR status NOT IN ('accepted','driver_arrived','in_progress','completed')", name='ck_rides_driver_when_assigned'),
    sa.CheckConstraint('commission_amount IS NULL OR commission_amount >= 0', name='ck_rides_commission_nonnegative'),
    sa.CheckConstraint('locked_fare > 0', name='ck_rides_locked_fare_positive'),
    sa.ForeignKeyConstraint(['driver_id'], ['drivers.driver_id'], ),
    sa.ForeignKeyConstraint(['fare_settings_id'], ['fare_settings.fare_settings_id'], ),
    sa.ForeignKeyConstraint(['passenger_id'], ['users.user_id'], ),
    sa.ForeignKeyConstraint(['vehicle_type_id'], ['vehicle_types.vehicle_type_id'], ),
    sa.PrimaryKeyConstraint('ride_id')
    )
    op.create_index(op.f('ix_rides_driver_id'), 'rides', ['driver_id'], unique=False)
    op.create_index(op.f('ix_rides_passenger_id'), 'rides', ['passenger_id'], unique=False)
    op.create_index('uq_rides_one_active_per_driver', 'rides', ['driver_id'], unique=True, postgresql_where=sa.text("status IN ('accepted','driver_arrived','in_progress')"))
    op.create_index('uq_rides_one_active_per_passenger', 'rides', ['passenger_id'], unique=True, postgresql_where=sa.text("status NOT IN ('completed','cancelled','no_driver_found')"))
    op.create_table('payments',
    sa.Column('payment_id', sa.BigInteger(), nullable=False),
    sa.Column('ride_id', sa.BigInteger(), nullable=False),
    sa.Column('amount', sa.Numeric(precision=8, scale=2), nullable=False),
    sa.Column('method', sa.Enum('cash', name='payment_method'), nullable=False),
    sa.Column('status', sa.Enum('pending', 'paid', name='payment_status'), nullable=False),
    sa.Column('flagged', sa.Boolean(), nullable=False),
    sa.Column('confirmed_at', sa.DateTime(timezone=True), nullable=True),
    sa.CheckConstraint('amount > 0', name='ck_payments_amount_positive'),
    sa.ForeignKeyConstraint(['ride_id'], ['rides.ride_id'], ),
    sa.PrimaryKeyConstraint('payment_id'),
    sa.UniqueConstraint('ride_id')
    )
    op.create_table('ride_locations',
    sa.Column('location_id', sa.BigInteger(), nullable=False),
    sa.Column('ride_id', sa.BigInteger(), nullable=False),
    sa.Column('driver_id', sa.BigInteger(), nullable=False),
    sa.Column('point', geoalchemy2.types.Geography(geometry_type='POINT', srid=4326, dimension=2, spatial_index=False, from_text='ST_GeogFromText', name='geography'), nullable=True),
    sa.Column('recorded_at', sa.DateTime(timezone=True), nullable=False),
    sa.ForeignKeyConstraint(['driver_id'], ['drivers.driver_id'], ),
    sa.ForeignKeyConstraint(['ride_id'], ['rides.ride_id'], ),
    sa.PrimaryKeyConstraint('location_id')
    )
    op.create_index(op.f('ix_ride_locations_ride_id'), 'ride_locations', ['ride_id'], unique=False)
    op.create_table('ride_offers',
    sa.Column('offer_id', sa.BigInteger(), nullable=False),
    sa.Column('ride_id', sa.BigInteger(), nullable=False),
    sa.Column('driver_id', sa.BigInteger(), nullable=False),
    sa.Column('offer_order', sa.Integer(), nullable=False),
    sa.Column('sent_at', sa.DateTime(timezone=True), nullable=False),
    sa.Column('response', sa.Enum('pending', 'accepted', 'rejected', 'timeout', 'withdrawn', name='offer_response'), nullable=False),
    sa.Column('responded_at', sa.DateTime(timezone=True), nullable=True),
    sa.ForeignKeyConstraint(['driver_id'], ['drivers.driver_id'], ),
    sa.ForeignKeyConstraint(['ride_id'], ['rides.ride_id'], ),
    sa.PrimaryKeyConstraint('offer_id')
    )
    op.create_index(op.f('ix_ride_offers_driver_id'), 'ride_offers', ['driver_id'], unique=False)
    op.create_index(op.f('ix_ride_offers_ride_id'), 'ride_offers', ['ride_id'], unique=False)
    op.create_index('uq_ride_offers_one_pending', 'ride_offers', ['ride_id'], unique=True, postgresql_where=sa.text("response = 'pending'"))
    op.create_table('ride_status_history',
    sa.Column('history_id', sa.BigInteger(), nullable=False),
    sa.Column('ride_id', sa.BigInteger(), nullable=False),
    sa.Column('from_status', postgresql.ENUM(name='ride_status', create_type=False), nullable=True),
    sa.Column('to_status', postgresql.ENUM(name='ride_status', create_type=False), nullable=False),
    sa.Column('changed_by', sa.BigInteger(), nullable=True),
    sa.Column('changed_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.ForeignKeyConstraint(['changed_by'], ['users.user_id'], ),
    sa.ForeignKeyConstraint(['ride_id'], ['rides.ride_id'], ),
    sa.PrimaryKeyConstraint('history_id')
    )
    op.create_index(op.f('ix_ride_status_history_ride_id'), 'ride_status_history', ['ride_id'], unique=False)

    # First fare-settings version. PLACEHOLDER: base and per-km are the sample values of
    # Appendix 3-B; the rounding step and the 10 % commission have no source in the report. An admin must set the real prices (FR-41).
    fare_settings = sa.table("fare_settings", sa.column("base_fare", sa.Numeric),
                             sa.column("price_per_km", sa.Numeric), sa.column("rounding_step", sa.Numeric),
                             sa.column("commission_rate", sa.Numeric), sa.column("currency", sa.String),
                             sa.column("note", sa.Text))
    op.bulk_insert(fare_settings, [{
        "base_fare": 1.00, "price_per_km": 0.30, "rounding_step": 0.10, "commission_rate": 0.10,
        "currency": "ILS",
        "note": "PLACEHOLDER. Base and per-km: Appendix 3-B samples. Rounding and commission: no source. Replace with approved prices before the pilot.",
    }])


def downgrade() -> None:
    op.drop_index(op.f('ix_ride_status_history_ride_id'), table_name='ride_status_history')
    op.drop_table('ride_status_history')
    op.drop_index('uq_ride_offers_one_pending', table_name='ride_offers', postgresql_where=sa.text("response = 'pending'"))
    op.drop_index(op.f('ix_ride_offers_ride_id'), table_name='ride_offers')
    op.drop_index(op.f('ix_ride_offers_driver_id'), table_name='ride_offers')
    op.drop_table('ride_offers')
    op.drop_index(op.f('ix_ride_locations_ride_id'), table_name='ride_locations')
    op.drop_table('ride_locations')
    op.drop_table('payments')
    op.drop_index('uq_rides_one_active_per_passenger', table_name='rides', postgresql_where=sa.text("status NOT IN ('completed','cancelled','no_driver_found')"))
    op.drop_index('uq_rides_one_active_per_driver', table_name='rides', postgresql_where=sa.text("status IN ('accepted','driver_arrived','in_progress')"))
    op.drop_index(op.f('ix_rides_passenger_id'), table_name='rides')
    op.drop_index(op.f('ix_rides_driver_id'), table_name='rides')
    op.drop_table('rides')
    op.drop_table('fare_settings')
    for name in ("payment_status", "payment_method", "offer_response", "cancelled_by", "ride_status"):
        op.execute(f"DROP TYPE IF EXISTS {name}")
