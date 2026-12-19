-- SafeBelt Supabase PostgreSQL Migration
-- Creates emergency_events table with UNIQUE(device_id, event_id) constraint, RLS policies, and indexes.

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- Table: emergency_events
CREATE TABLE IF NOT EXISTS public.emergency_events (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    device_id TEXT NOT NULL,
    event_id TEXT NOT NULL,
    event_type TEXT NOT NULL CHECK (event_type IN ('FALL', 'SOS')),
    battery_percentage INTEGER NOT NULL CHECK (battery_percentage >= 0 AND battery_percentage <= 100),
    received_at TIMESTAMPTZ NOT NULL,
    latitude DOUBLE PRECISION NULL,
    longitude DOUBLE PRECISION NULL,
    accuracy_meters DOUBLE PRECISION NULL,
    location_available BOOLEAN NOT NULL,
    location_source TEXT NULL,
    state TEXT NOT NULL CHECK (state IN ('RECEIVED', 'LINE_PENDING', 'LINE_SENT', 'FAILED')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT unique_device_event UNIQUE (device_id, event_id)
);

-- Table: line_webhooks
CREATE TABLE IF NOT EXISTS public.line_webhooks (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    source_type TEXT NULL,
    user_id TEXT NULL,
    group_id TEXT NULL,
    raw_payload JSONB NULL,
    received_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Indexes for performance & quick idempotency lookup
CREATE INDEX IF NOT EXISTS idx_emergency_device_event ON public.emergency_events(device_id, event_id);
CREATE INDEX IF NOT EXISTS idx_emergency_state ON public.emergency_events(state);

-- Enable Row Level Security (RLS) for data protection
ALTER TABLE public.emergency_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.line_webhooks ENABLE ROW LEVEL SECURITY;

-- Block public unauthenticated access (Idempotent policy creation)
DROP POLICY IF EXISTS "Deny public access to emergency_events" ON public.emergency_events;
CREATE POLICY "Deny public access to emergency_events" ON public.emergency_events FOR ALL USING (false);

DROP POLICY IF EXISTS "Deny public access to line_webhooks" ON public.line_webhooks;
CREATE POLICY "Deny public access to line_webhooks" ON public.line_webhooks FOR ALL USING (false);
