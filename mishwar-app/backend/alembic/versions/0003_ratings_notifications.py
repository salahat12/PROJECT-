"""Ratings, notifications and device tokens (Build Step 3), one open offer per driver, and a
lock on money columns after a ride is completed (FR-39, FR-105).

Revision ID: 0003
Revises: 0002
Create Date: 2026-12-25
"""
import sqlalchemy as sa

from alembic import op

revision = '0003'
down_revision = '0002'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table('device_tokens',
    sa.Column('token_id', sa.BigInteger(), nullable=False),
    sa.Column('user_id', sa.BigInteger(), nullable=False),
    sa.Column('fcm_token', sa.String(length=512), nullable=False),
    sa.Column('platform', sa.Enum('android', 'ios', name='device_platform'), nullable=False),
    sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.ForeignKeyConstraint(['user_id'], ['users.user_id'], ),
    sa.PrimaryKeyConstraint('token_id'),
    sa.UniqueConstraint('fcm_token')
    )
    op.create_index(op.f('ix_device_tokens_user_id'), 'device_tokens', ['user_id'], unique=False)
    op.create_table('notifications',
    sa.Column('notification_id', sa.BigInteger(), nullable=False),
    sa.Column('user_id', sa.BigInteger(), nullable=False),
    sa.Column('type', sa.String(length=40), nullable=False),
    sa.Column('title', sa.String(length=120), nullable=False),
    sa.Column('body', sa.String(length=500), nullable=False),
    sa.Column('ride_id', sa.BigInteger(), nullable=True),
    sa.Column('is_read', sa.Boolean(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.ForeignKeyConstraint(['ride_id'], ['rides.ride_id'], ),
    sa.ForeignKeyConstraint(['user_id'], ['users.user_id'], ),
    sa.PrimaryKeyConstraint('notification_id')
    )
    op.create_index('ix_notifications_user_newest', 'notifications', ['user_id', 'notification_id'], unique=False)
    op.create_table('ratings',
    sa.Column('rating_id', sa.BigInteger(), nullable=False),
    sa.Column('ride_id', sa.BigInteger(), nullable=False),
    sa.Column('rater_id', sa.BigInteger(), nullable=False),
    sa.Column('ratee_id', sa.BigInteger(), nullable=False),
    sa.Column('stars', sa.SmallInteger(), nullable=False),
    sa.Column('comment', sa.String(length=200), nullable=True),
    sa.Column('is_hidden', sa.Boolean(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.CheckConstraint('rater_id <> ratee_id', name='ck_ratings_not_self'),
    sa.CheckConstraint('stars BETWEEN 1 AND 5', name='ck_ratings_stars'),
    sa.ForeignKeyConstraint(['ratee_id'], ['users.user_id'], ),
    sa.ForeignKeyConstraint(['rater_id'], ['users.user_id'], ),
    sa.ForeignKeyConstraint(['ride_id'], ['rides.ride_id'], ),
    sa.PrimaryKeyConstraint('rating_id'),
    sa.UniqueConstraint('ride_id', 'rater_id', name='uq_ratings_once_per_party')
    )
    op.create_index(op.f('ix_ratings_ratee_id'), 'ratings', ['ratee_id'], unique=False)
    op.create_index('uq_ride_offers_one_pending_per_driver', 'ride_offers', ['driver_id'], unique=True, postgresql_where=sa.text("response = 'pending'"))

    op.execute("""
        CREATE FUNCTION lock_ride_money() RETURNS trigger AS $$
        BEGIN
            RAISE EXCEPTION 'Fare and commission cannot change after completion';
        END $$ LANGUAGE plpgsql""")
    op.execute("""
        CREATE TRIGGER trg_rides_lock_money BEFORE UPDATE ON rides FOR EACH ROW
        WHEN (OLD.status = 'completed' AND (OLD.locked_fare, OLD.quoted_fare, OLD.commission_amount)
              IS DISTINCT FROM (NEW.locked_fare, NEW.quoted_fare, NEW.commission_amount))
        EXECUTE FUNCTION lock_ride_money()""")
    op.execute("""
        CREATE TRIGGER trg_payments_lock_amount BEFORE UPDATE ON payments FOR EACH ROW
        WHEN (OLD.amount IS DISTINCT FROM NEW.amount)
        EXECUTE FUNCTION lock_ride_money()""")


def downgrade() -> None:
    op.execute("DROP TRIGGER trg_payments_lock_amount ON payments")
    op.execute("DROP TRIGGER trg_rides_lock_money ON rides")
    op.execute("DROP FUNCTION lock_ride_money()")
    op.drop_index('uq_ride_offers_one_pending_per_driver', table_name='ride_offers', postgresql_where=sa.text("response = 'pending'"))
    op.drop_index(op.f('ix_ratings_ratee_id'), table_name='ratings')
    op.drop_table('ratings')
    op.drop_index('ix_notifications_user_newest', table_name='notifications')
    op.drop_table('notifications')
    op.drop_index(op.f('ix_device_tokens_user_id'), table_name='device_tokens')
    op.drop_table('device_tokens')
    op.execute("DROP TYPE IF EXISTS device_platform")
