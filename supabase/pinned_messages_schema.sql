-- Add is_pinned column to messages table to support the Pinned Messages feature
ALTER TABLE public.messages
ADD COLUMN IF NOT EXISTS is_pinned BOOLEAN DEFAULT FALSE;

-- Ensure Realtime picks up the change
ALTER TABLE public.messages REPLICA IDENTITY FULL;
