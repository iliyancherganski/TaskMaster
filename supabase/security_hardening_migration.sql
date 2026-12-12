-- ============================================================
-- TaskMaster Security Hardening Migration
-- Run this in your Supabase SQL Editor AFTER creating a user account
-- (or signing up via the TaskMaster top-bar Sign In button) to lock down
-- anonymous REST & Storage access and enforce bucket MIME/size restrictions.
-- ============================================================

-- 1. Drop unused plaintext password column from Users
ALTER TABLE public."Users" DROP COLUMN IF EXISTS password;

-- 2. Harden SECURITY DEFINER trigger function search_path
ALTER FUNCTION public.handle_new_user() SET search_path = public;

-- 3. Enforce 50 MB size cap and safe MIME allowlist on Storage buckets
UPDATE storage.buckets
SET
    file_size_limit = 52428800,
    allowed_mime_types = ARRAY[
        'image/png', 'image/jpeg', 'image/gif', 'image/webp', 'image/bmp', 'image/avif',
        'video/mp4', 'video/webm', 'video/ogg', 'video/quicktime',
        'audio/mpeg', 'audio/wav', 'audio/ogg',
        'application/pdf', 'text/plain', 'text/markdown', 'text/csv', 'application/json',
        'application/zip', 'application/x-7z-compressed', 'application/vnd.rar',
        'application/msword', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'application/vnd.ms-excel', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'application/vnd.ms-powerpoint', 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
        'application/octet-stream'
    ]
WHERE id IN ('task-attachments', 'idea-attachments');

-- 4. Lock down Storage Policies to authenticated users
DROP POLICY IF EXISTS "Public task attachments access" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated task attachments select" ON storage.objects;
CREATE POLICY "Authenticated task attachments select" ON storage.objects
    FOR SELECT TO authenticated USING (bucket_id = 'task-attachments' AND (select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Authenticated users can upload task attachments" ON storage.objects;
CREATE POLICY "Authenticated users can upload task attachments" ON storage.objects
    FOR INSERT TO authenticated WITH CHECK (bucket_id = 'task-attachments' AND (select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Authenticated users can update task attachments" ON storage.objects;
CREATE POLICY "Authenticated users can update task attachments" ON storage.objects
    FOR UPDATE TO authenticated
    USING (bucket_id = 'task-attachments' AND (select auth.uid()) IS NOT NULL)
    WITH CHECK (bucket_id = 'task-attachments' AND (select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Authenticated users can delete task attachments" ON storage.objects;
CREATE POLICY "Authenticated users can delete task attachments" ON storage.objects
    FOR DELETE TO authenticated USING (bucket_id = 'task-attachments' AND (select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Public idea attachments access" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated idea attachments select" ON storage.objects;
CREATE POLICY "Authenticated idea attachments select" ON storage.objects
    FOR SELECT TO authenticated USING (bucket_id = 'idea-attachments' AND (select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Public idea attachments upload" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated idea attachments upload" ON storage.objects;
CREATE POLICY "Authenticated idea attachments upload" ON storage.objects
    FOR INSERT TO authenticated WITH CHECK (bucket_id = 'idea-attachments' AND (select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Public idea attachments update" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated idea attachments update" ON storage.objects;
CREATE POLICY "Authenticated idea attachments update" ON storage.objects
    FOR UPDATE TO authenticated
    USING (bucket_id = 'idea-attachments' AND (select auth.uid()) IS NOT NULL)
    WITH CHECK (bucket_id = 'idea-attachments' AND (select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Public idea attachments delete" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated idea attachments delete" ON storage.objects;
CREATE POLICY "Authenticated idea attachments delete" ON storage.objects
    FOR DELETE TO authenticated USING (bucket_id = 'idea-attachments' AND (select auth.uid()) IS NOT NULL);

-- 5. Restrict Row-Level Security (RLS) on all tables to authenticated users
DO $$
DECLARE
    tbl TEXT;
BEGIN
    FOREACH tbl IN ARRAY ARRAY[
        'Users', 'Skills', 'UsersSkills', 'Projects', 'Status', 'TaskTypes',
        'Tasks', 'TasksUsers', 'TaskTypes_Tasks', 'Resources', 'Files',
        'Softwares', 'Tasks_Softwares', 'StudyGroups', 'StudyGroupConnections',
        'EducationalMaterials', 'Tasks_EducationalMaterials',
        'IdeaBoards', 'IdeaNotes', 'IdeaStrings'
    ]
    LOOP
        IF EXISTS (
            SELECT 1 FROM information_schema.tables
            WHERE table_schema = 'public' AND table_name = tbl
        ) THEN
            EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', tbl);
            EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', 'Team access ' || tbl, tbl);
            EXECUTE format(
                'CREATE POLICY %I ON public.%I FOR ALL TO authenticated USING ((select auth.uid()) IS NOT NULL) WITH CHECK ((select auth.uid()) IS NOT NULL)',
                'Team access ' || tbl,
                tbl
            );
        END IF;
    END LOOP;
END $$;
