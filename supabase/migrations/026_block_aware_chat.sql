-- ============================================================
-- RIDEWISE: BLOCK-AWARE CHAT & RELATIONSHIP UPDATES
-- ============================================================

BEGIN;

-- 1. Update get_contact_relationship to include blocking status
CREATE OR REPLACE FUNCTION public.get_contact_relationship(target_user_id uuid)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_i_added_them boolean;
  v_they_added_me boolean;
  v_i_blocked_them boolean;
  v_they_blocked_me boolean;
BEGIN
  SELECT EXISTS (
    SELECT 1 FROM public.contacts WHERE user_id = auth.uid() AND contact_id = target_user_id
  ) INTO v_i_added_them;

  SELECT EXISTS (
    SELECT 1 FROM public.contacts WHERE user_id = target_user_id AND contact_id = auth.uid()
  ) INTO v_they_added_me;

  SELECT EXISTS (
    SELECT 1 FROM public.blocked_users WHERE blocker_id = auth.uid() AND blocked_id = target_user_id
  ) INTO v_i_blocked_them;

  SELECT EXISTS (
    SELECT 1 FROM public.blocked_users WHERE blocker_id = target_user_id AND blocked_id = auth.uid()
  ) INTO v_they_blocked_me;

  RETURN json_build_object(
    'i_added_them', v_i_added_them,
    'they_added_me', v_they_added_me,
    'is_mutual', v_i_added_them AND v_they_added_me,
    'i_blocked_them', v_i_blocked_them,
    'they_blocked_me', v_they_blocked_me
  );
END;
$$;

-- 2. Update Messages RLS Policies to be block-aware for 1-on-1 chats

DROP POLICY IF EXISTS "messages_select_policy" ON public.messages;
CREATE POLICY "messages_select_policy"
ON public.messages
FOR SELECT
TO authenticated
USING (
    public.is_room_participant(room_id)
    AND (
        -- Always allow if it's a Group or Community chat
        EXISTS (
            SELECT 1 FROM public.chat_rooms
            WHERE id = room_id
            AND (is_group = true OR community_id IS NOT NULL)
        )
        OR
        -- In 1-on-1 chats, hide messages if a block exists between sender and viewer (auth.uid())
        NOT EXISTS (
            SELECT 1 FROM public.blocked_users bu
            WHERE (bu.blocker_id = auth.uid() AND bu.blocked_id = messages.sender_id)
               OR (bu.blocker_id = messages.sender_id AND bu.blocked_id = auth.uid())
        )
    )
);

DROP POLICY IF EXISTS "messages_insert_policy" ON public.messages;
CREATE POLICY "messages_insert_policy"
ON public.messages
FOR INSERT
TO authenticated
WITH CHECK (
    auth.uid() = sender_id
    AND public.is_room_participant(room_id)
    AND (
        -- Always allow if it's a Group or Community chat
        EXISTS (
            SELECT 1 FROM public.chat_rooms
            WHERE id = room_id
            AND (is_group = true OR community_id IS NOT NULL)
        )
        OR
        -- In 1-on-1 chats, prevent sending if a block exists between participants
        NOT EXISTS (
            SELECT 1 FROM public.chat_participants cp
            JOIN public.blocked_users bu ON (
                (bu.blocker_id = auth.uid() AND bu.blocked_id = cp.user_id) OR
                (bu.blocker_id = cp.user_id AND bu.blocked_id = auth.uid())
            )
            WHERE cp.room_id = messages.room_id
            AND cp.user_id != auth.uid()
        )
    )
);

DROP POLICY IF EXISTS "messages_update_policy" ON public.messages;
CREATE POLICY "messages_update_policy"
ON public.messages
FOR UPDATE
TO authenticated
USING (
    public.is_room_participant(room_id)
    AND (
        -- Always allow if it's a Group or Community chat
        EXISTS (
            SELECT 1 FROM public.chat_rooms
            WHERE id = room_id
            AND (is_group = true OR community_id IS NOT NULL)
        )
        OR
        -- In 1-on-1 chats, prevent updates if a block exists (except for self-unblocking/metadata if applicable, but standard messages don't have that)
        NOT EXISTS (
            SELECT 1 FROM public.chat_participants cp
            JOIN public.blocked_users bu ON (
                (bu.blocker_id = auth.uid() AND bu.blocked_id = cp.user_id) OR
                (bu.blocker_id = cp.user_id AND bu.blocked_id = auth.uid())
            )
            WHERE cp.room_id = messages.room_id
            AND cp.user_id != auth.uid()
        )
    )
)
WITH CHECK (
    public.is_room_participant(room_id)
);

COMMIT;
