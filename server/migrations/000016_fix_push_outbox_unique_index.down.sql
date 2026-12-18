DROP INDEX IF EXISTS idx_push_outbox_event_device;

CREATE UNIQUE INDEX IF NOT EXISTS idx_push_outbox_event_device
    ON push_outbox(event_id, device_id)
    WHERE device_id IS NOT NULL;
