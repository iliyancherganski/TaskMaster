-- ============================================================
-- TaskMaster Database Schema for Supabase (PostgreSQL)
-- Implements complete relational schema for small team task management
-- ============================================================

-- 1. Enable required extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ============================================================
-- 2. Create Tables
-- ============================================================

-- 2.1 Users table (Integrates with Supabase Auth; credentials managed exclusively by auth.users)
CREATE TABLE IF NOT EXISTS public."Users" (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    "Name" TEXT NOT NULL,
    email TEXT NOT NULL UNIQUE,
    avatar_url TEXT,
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL,
    updated_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

ALTER TABLE public."Users" DROP COLUMN IF EXISTS password;

-- 2.2 Skills table
CREATE TABLE IF NOT EXISTS public."Skills" (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL UNIQUE,
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- 2.3 UsersSkills junction table
CREATE TABLE IF NOT EXISTS public."UsersSkills" (
    "User_Id" UUID NOT NULL REFERENCES public."Users"(id) ON DELETE CASCADE,
    "Skill_Id" UUID NOT NULL REFERENCES public."Skills"(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL,
    PRIMARY KEY ("User_Id", "Skill_Id")
);

-- 2.4 Projects table
CREATE TABLE IF NOT EXISTS public."Projects" (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    description TEXT,
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL,
    updated_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- 2.5 Status table
CREATE TABLE IF NOT EXISTS public."Status" (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL UNIQUE,
    description TEXT,
    color TEXT NOT NULL DEFAULT '#64748b',
    position INT DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- 2.6 TaskTypes table
CREATE TABLE IF NOT EXISTS public."TaskTypes" (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL UNIQUE,
    color TEXT NOT NULL DEFAULT '#3b82f6',
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- 2.7 Tasks core table
CREATE TABLE IF NOT EXISTS public."Tasks" (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    description TEXT,
    status_id UUID REFERENCES public."Status"(id) ON DELETE SET NULL,
    "Task_Parent_Id" UUID REFERENCES public."Tasks"(id) ON DELETE CASCADE,
    "Project_id" UUID REFERENCES public."Projects"(id) ON DELETE SET NULL,
    position INT DEFAULT 0,
    due_date TIMESTAMPTZ,
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL,
    updated_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- 2.8 TasksUsers junction table for assignments
CREATE TABLE IF NOT EXISTS public."TasksUsers" (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    "Task_Id" UUID NOT NULL REFERENCES public."Tasks"(id) ON DELETE CASCADE,
    "User_Id" UUID NOT NULL REFERENCES public."Users"(id) ON DELETE CASCADE,
    role TEXT DEFAULT 'assignee',
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL,
    CONSTRAINT unique_task_user UNIQUE ("Task_Id", "User_Id")
);

-- 2.9 TaskTypes_Tasks junction table
CREATE TABLE IF NOT EXISTS public."TaskTypes_Tasks" (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    "Task_Id" UUID NOT NULL REFERENCES public."Tasks"(id) ON DELETE CASCADE,
    "TaskType_Id" UUID NOT NULL REFERENCES public."TaskTypes"(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL,
    CONSTRAINT unique_task_type UNIQUE ("Task_Id", "TaskType_Id")
);

-- 2.10 Resources table
CREATE TABLE IF NOT EXISTS public."Resources" (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    description TEXT,
    "Task_Id" UUID NOT NULL REFERENCES public."Tasks"(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- 2.11 Files table (Links to Supabase Storage)
CREATE TABLE IF NOT EXISTS public."Files" (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    "Url" TEXT NOT NULL,
    "Resource_Id" UUID NOT NULL REFERENCES public."Resources"(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- 2.12 Softwares table
CREATE TABLE IF NOT EXISTS public."Softwares" (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL UNIQUE,
    icon_url TEXT NOT NULL,
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- 2.13 Tasks_Softwares junction table
CREATE TABLE IF NOT EXISTS public."Tasks_Softwares" (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    "Task_Id" UUID NOT NULL REFERENCES public."Tasks"(id) ON DELETE CASCADE,
    "Software_Id" UUID NOT NULL REFERENCES public."Softwares"(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL,
    CONSTRAINT unique_task_software UNIQUE ("Task_Id", "Software_Id")
);

-- ============================================================
-- 3. Indexes for High Performance
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_tasks_status_id ON public."Tasks"(status_id);
CREATE INDEX IF NOT EXISTS idx_tasks_project_id ON public."Tasks"("Project_id");
CREATE INDEX IF NOT EXISTS idx_tasks_parent_id ON public."Tasks"("Task_Parent_Id");
CREATE INDEX IF NOT EXISTS idx_tasks_users_task_id ON public."TasksUsers"("Task_Id");
CREATE INDEX IF NOT EXISTS idx_tasks_users_user_id ON public."TasksUsers"("User_Id");
CREATE INDEX IF NOT EXISTS idx_tasktypes_tasks_task_id ON public."TaskTypes_Tasks"("Task_Id");
CREATE INDEX IF NOT EXISTS idx_tasks_softwares_task_id ON public."Tasks_Softwares"("Task_Id");
CREATE INDEX IF NOT EXISTS idx_tasks_softwares_software_id ON public."Tasks_Softwares"("Software_Id");
CREATE INDEX IF NOT EXISTS idx_resources_task_id ON public."Resources"("Task_Id");
CREATE INDEX IF NOT EXISTS idx_files_resource_id ON public."Files"("Resource_Id");

-- ============================================================
-- 4. Automatic User Sync Trigger from Supabase Auth
-- ============================================================
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO public."Users" (id, "Name", email, avatar_url)
    VALUES (
        NEW.id,
        COALESCE(NEW.raw_user_meta_data->>'full_name', NEW.raw_user_meta_data->>'name', split_part(NEW.email, '@', 1)),
        NEW.email,
        NEW.raw_user_meta_data->>'avatar_url'
    )
    ON CONFLICT (id) DO UPDATE
    SET 
        "Name" = EXCLUDED."Name",
        email = EXCLUDED.email,
        avatar_url = COALESCE(EXCLUDED.avatar_url, public."Users".avatar_url),
        updated_at = timezone('utc'::text, now());
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
    AFTER INSERT OR UPDATE ON auth.users
    FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- ============================================================
-- 5. Supabase Storage Bucket Setup (50 MB cap, safe MIME allowlist)
-- ============================================================
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'task-attachments',
    'task-attachments',
    true,
    52428800,
    ARRAY[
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
)
ON CONFLICT (id) DO UPDATE SET
    public = true,
    file_size_limit = EXCLUDED.file_size_limit,
    allowed_mime_types = EXCLUDED.allowed_mime_types;

-- Storage policies (restricted to authenticated users; prevents anonymous enumeration/upload/deletion)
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

-- ============================================================
-- 6. Row Level Security (RLS) Policies
-- ============================================================
ALTER TABLE public."Users" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."Skills" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."UsersSkills" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."Projects" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."Status" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."TaskTypes" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."Tasks" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."TasksUsers" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."TaskTypes_Tasks" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."Resources" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."Files" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."Softwares" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."Tasks_Softwares" ENABLE ROW LEVEL SECURITY;

-- Allow authenticated team members access on all tables (blocks unauthenticated anon scraping/writes)
DROP POLICY IF EXISTS "Team access Users" ON public."Users";
CREATE POLICY "Team access Users" ON public."Users"
    FOR ALL TO authenticated USING ((select auth.uid()) IS NOT NULL) WITH CHECK ((select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Team access Skills" ON public."Skills";
CREATE POLICY "Team access Skills" ON public."Skills"
    FOR ALL TO authenticated USING ((select auth.uid()) IS NOT NULL) WITH CHECK ((select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Team access UsersSkills" ON public."UsersSkills";
CREATE POLICY "Team access UsersSkills" ON public."UsersSkills"
    FOR ALL TO authenticated USING ((select auth.uid()) IS NOT NULL) WITH CHECK ((select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Team access Projects" ON public."Projects";
CREATE POLICY "Team access Projects" ON public."Projects"
    FOR ALL TO authenticated USING ((select auth.uid()) IS NOT NULL) WITH CHECK ((select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Team access Status" ON public."Status";
CREATE POLICY "Team access Status" ON public."Status"
    FOR ALL TO authenticated USING ((select auth.uid()) IS NOT NULL) WITH CHECK ((select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Team access TaskTypes" ON public."TaskTypes";
CREATE POLICY "Team access TaskTypes" ON public."TaskTypes"
    FOR ALL TO authenticated USING ((select auth.uid()) IS NOT NULL) WITH CHECK ((select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Team access Tasks" ON public."Tasks";
CREATE POLICY "Team access Tasks" ON public."Tasks"
    FOR ALL TO authenticated USING ((select auth.uid()) IS NOT NULL) WITH CHECK ((select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Team access TasksUsers" ON public."TasksUsers";
CREATE POLICY "Team access TasksUsers" ON public."TasksUsers"
    FOR ALL TO authenticated USING ((select auth.uid()) IS NOT NULL) WITH CHECK ((select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Team access TaskTypes_Tasks" ON public."TaskTypes_Tasks";
CREATE POLICY "Team access TaskTypes_Tasks" ON public."TaskTypes_Tasks"
    FOR ALL TO authenticated USING ((select auth.uid()) IS NOT NULL) WITH CHECK ((select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Team access Resources" ON public."Resources";
CREATE POLICY "Team access Resources" ON public."Resources"
    FOR ALL TO authenticated USING ((select auth.uid()) IS NOT NULL) WITH CHECK ((select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Team access Files" ON public."Files";
CREATE POLICY "Team access Files" ON public."Files"
    FOR ALL TO authenticated USING ((select auth.uid()) IS NOT NULL) WITH CHECK ((select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Team access Softwares" ON public."Softwares";
CREATE POLICY "Team access Softwares" ON public."Softwares"
    FOR ALL TO authenticated USING ((select auth.uid()) IS NOT NULL) WITH CHECK ((select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Team access Tasks_Softwares" ON public."Tasks_Softwares";
CREATE POLICY "Team access Tasks_Softwares" ON public."Tasks_Softwares"
    FOR ALL TO authenticated USING ((select auth.uid()) IS NOT NULL) WITH CHECK ((select auth.uid()) IS NOT NULL);

-- ============================================================
-- 7. Seed Initial Data (Default Statuses, Types, Project)
-- ============================================================
INSERT INTO public."Status" (name, description, color, position)
VALUES 
    ('Backlog', 'Tasks awaiting prioritization or grooming', '#64748b', 0),
    ('To Do', 'Ready to start development', '#3b82f6', 1),
    ('In Progress', 'Actively being worked on', '#f59e0b', 2),
    ('In Review', 'Code review, testing or client feedback', '#8b5cf6', 3),
    ('Done', 'Completed and verified', '#10b981', 4)
ON CONFLICT (name) DO UPDATE 
SET color = EXCLUDED.color, position = EXCLUDED.position;

INSERT INTO public."TaskTypes" (name, color)
VALUES
    ('Feature', '#3b82f6'),
    ('Bug', '#ef4444'),
    ('Improvement', '#10b981'),
    ('Design', '#ec4899'),
    ('Documentation', '#8b5cf6')
ON CONFLICT (name) DO UPDATE SET color = EXCLUDED.color;

INSERT INTO public."Skills" (name)
VALUES
    ('Frontend (React / Next.js)'),
    ('Backend (Node / Supabase)'),
    ('UI/UX Design'),
    ('Database & SQL'),
    ('DevOps & CI/CD'),
    ('QA & Testing')
ON CONFLICT (name) DO NOTHING;

INSERT INTO public."Projects" (name, description)
SELECT 'TaskMaster Sprint 1', 'Main sprint for building the TaskMaster single-page Kanban application'
WHERE NOT EXISTS (SELECT 1 FROM public."Projects" WHERE name = 'TaskMaster Sprint 1');

INSERT INTO public."Softwares" (name, icon_url)
VALUES
    ('Blender', 'https://cdn.jsdelivr.net/gh/devicons/devicon/icons/blender/blender-original.svg'),
    ('Figma', 'https://cdn.jsdelivr.net/gh/devicons/devicon/icons/figma/figma-original.svg'),
    ('Photoshop', 'https://cdn.jsdelivr.net/gh/devicons/devicon/icons/photoshop/photoshop-plain.svg'),
    ('VS Code', 'https://cdn.jsdelivr.net/gh/devicons/devicon/icons/vscode/vscode-original.svg'),
    ('Unreal Engine', 'https://cdn.jsdelivr.net/gh/devicons/devicon/icons/unrealengine/unrealengine-original.svg'),
    ('Illustrator', 'https://cdn.jsdelivr.net/gh/devicons/devicon/icons/illustrator/illustrator-plain.svg')
ON CONFLICT (name) DO NOTHING;

-- ============================================================
-- 8. Educational Materials & Knowledge Hub
-- ============================================================

-- 8.1 StudyGroups table (Supports nested subgroups via parent_id)
CREATE TABLE IF NOT EXISTS public."StudyGroups" (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    description TEXT,
    color TEXT NOT NULL DEFAULT '#3b82f6',
    icon TEXT DEFAULT 'folder',
    parent_id UUID REFERENCES public."StudyGroups"(id) ON DELETE CASCADE,
    tags TEXT[] DEFAULT '{}'::TEXT[],
    position INT DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL,
    updated_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- 8.2 StudyGroupConnections table (Cross-group relationships)
CREATE TABLE IF NOT EXISTS public."StudyGroupConnections" (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    source_group_id UUID NOT NULL REFERENCES public."StudyGroups"(id) ON DELETE CASCADE,
    target_group_id UUID NOT NULL REFERENCES public."StudyGroups"(id) ON DELETE CASCADE,
    label TEXT,
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL,
    CONSTRAINT unique_group_connection UNIQUE (source_group_id, target_group_id),
    CONSTRAINT no_self_connection CHECK (source_group_id <> target_group_id)
);

-- 8.3 EducationalMaterials table
CREATE TABLE IF NOT EXISTS public."EducationalMaterials" (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    title TEXT NOT NULL,
    url TEXT,
    type TEXT NOT NULL DEFAULT 'website',
    description TEXT,
    group_id UUID REFERENCES public."StudyGroups"(id) ON DELETE SET NULL,
    tags TEXT[] DEFAULT '{}'::TEXT[],
    difficulty TEXT DEFAULT 'Intermediate',
    is_favorite BOOLEAN DEFAULT false,
    estimated_duration TEXT,
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL,
    updated_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- 8.4 Tasks_EducationalMaterials junction table
CREATE TABLE IF NOT EXISTS public."Tasks_EducationalMaterials" (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    task_id UUID NOT NULL REFERENCES public."Tasks"(id) ON DELETE CASCADE,
    material_id UUID NOT NULL REFERENCES public."EducationalMaterials"(id) ON DELETE CASCADE,
    notes TEXT,
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL,
    CONSTRAINT unique_task_material UNIQUE (task_id, material_id)
);

-- 8.5 Indexes
CREATE INDEX IF NOT EXISTS idx_studygroups_parent_id ON public."StudyGroups"(parent_id);
CREATE INDEX IF NOT EXISTS idx_materials_group_id ON public."EducationalMaterials"(group_id);
CREATE INDEX IF NOT EXISTS idx_tasks_edumaterials_task ON public."Tasks_EducationalMaterials"(task_id);
CREATE INDEX IF NOT EXISTS idx_tasks_edumaterials_mat ON public."Tasks_EducationalMaterials"(material_id);
CREATE INDEX IF NOT EXISTS idx_groupconn_source ON public."StudyGroupConnections"(source_group_id);
CREATE INDEX IF NOT EXISTS idx_groupconn_target ON public."StudyGroupConnections"(target_group_id);

-- 8.6 Row Level Security
ALTER TABLE public."StudyGroups" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."StudyGroupConnections" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."EducationalMaterials" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."Tasks_EducationalMaterials" ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Team access StudyGroups" ON public."StudyGroups";
CREATE POLICY "Team access StudyGroups" ON public."StudyGroups"
    FOR ALL TO authenticated USING ((select auth.uid()) IS NOT NULL) WITH CHECK ((select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Team access StudyGroupConnections" ON public."StudyGroupConnections";
CREATE POLICY "Team access StudyGroupConnections" ON public."StudyGroupConnections"
    FOR ALL TO authenticated USING ((select auth.uid()) IS NOT NULL) WITH CHECK ((select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Team access EducationalMaterials" ON public."EducationalMaterials";
CREATE POLICY "Team access EducationalMaterials" ON public."EducationalMaterials"
    FOR ALL TO authenticated USING ((select auth.uid()) IS NOT NULL) WITH CHECK ((select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Team access Tasks_EducationalMaterials" ON public."Tasks_EducationalMaterials";
CREATE POLICY "Team access Tasks_EducationalMaterials" ON public."Tasks_EducationalMaterials"
    FOR ALL TO authenticated USING ((select auth.uid()) IS NOT NULL) WITH CHECK ((select auth.uid()) IS NOT NULL);

-- ============================================================
-- 9. Idea Boards & Physical String Connections
-- ============================================================

-- 9.1 IdeaBoards (Stores theme, nested boards & preferences per project or global)
CREATE TABLE IF NOT EXISTS public."IdeaBoards" (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    project_id UUID REFERENCES public."Projects"(id) ON DELETE CASCADE,
    name TEXT NOT NULL DEFAULT 'Main Board',
    parent_board_id UUID REFERENCES public."IdeaBoards"(id) ON DELETE CASCADE,
    icon TEXT DEFAULT 'folder',
    theme TEXT NOT NULL DEFAULT 'cork',
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL,
    updated_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

ALTER TABLE public."IdeaBoards" ADD COLUMN IF NOT EXISTS name TEXT NOT NULL DEFAULT 'Main Board';
ALTER TABLE public."IdeaBoards" ADD COLUMN IF NOT EXISTS parent_board_id UUID REFERENCES public."IdeaBoards"(id) ON DELETE CASCADE;
ALTER TABLE public."IdeaBoards" ADD COLUMN IF NOT EXISTS icon TEXT DEFAULT 'folder';

DROP INDEX IF EXISTS public.idx_ideaboards_project_id;
CREATE INDEX IF NOT EXISTS idx_ideaboards_project_id ON public."IdeaBoards"(project_id);
CREATE INDEX IF NOT EXISTS idx_ideaboards_parent ON public."IdeaBoards"(parent_board_id);

-- 9.2 IdeaNotes table
CREATE TABLE IF NOT EXISTS public."IdeaNotes" (
    id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
    project_id UUID REFERENCES public."Projects"(id) ON DELETE CASCADE,
    board_id UUID REFERENCES public."IdeaBoards"(id) ON DELETE CASCADE,
    sub_board_id UUID,
    icon TEXT,
    type TEXT NOT NULL DEFAULT 'text',
    title TEXT NOT NULL DEFAULT 'New Idea',
    content TEXT DEFAULT '',
    file_url TEXT,
    file_name TEXT,
    file_size BIGINT,
    task_id UUID REFERENCES public."Tasks"(id) ON DELETE SET NULL,
    color TEXT NOT NULL DEFAULT 'yellow',
    pin_color TEXT NOT NULL DEFAULT 'red',
    x DOUBLE PRECISION NOT NULL DEFAULT 100,
    y DOUBLE PRECISION NOT NULL DEFAULT 100,
    width DOUBLE PRECISION NOT NULL DEFAULT 300,
    height DOUBLE PRECISION,
    is_scratched BOOLEAN DEFAULT FALSE,
    rotation DOUBLE PRECISION NOT NULL DEFAULT 0,
    z_index INT NOT NULL DEFAULT 1,
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL,
    updated_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

ALTER TABLE public."IdeaNotes" ADD COLUMN IF NOT EXISTS board_id UUID REFERENCES public."IdeaBoards"(id) ON DELETE CASCADE;
ALTER TABLE public."IdeaNotes" ADD COLUMN IF NOT EXISTS sub_board_id UUID;
ALTER TABLE public."IdeaNotes" ADD COLUMN IF NOT EXISTS icon TEXT;
ALTER TABLE public."IdeaNotes" ADD COLUMN IF NOT EXISTS height DOUBLE PRECISION;
ALTER TABLE public."IdeaNotes" ADD COLUMN IF NOT EXISTS is_scratched BOOLEAN DEFAULT FALSE;

-- 9.3 IdeaStrings table (Physical string connections between notes)
CREATE TABLE IF NOT EXISTS public."IdeaStrings" (
    id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
    project_id UUID REFERENCES public."Projects"(id) ON DELETE CASCADE,
    board_id UUID REFERENCES public."IdeaBoards"(id) ON DELETE CASCADE,
    from_note_id TEXT NOT NULL REFERENCES public."IdeaNotes"(id) ON DELETE CASCADE,
    to_note_id TEXT NOT NULL REFERENCES public."IdeaNotes"(id) ON DELETE CASCADE,
    color TEXT NOT NULL DEFAULT 'red',
    label TEXT,
    tension TEXT NOT NULL DEFAULT 'normal',
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL,
    CONSTRAINT unique_idea_string UNIQUE (from_note_id, to_note_id)
);

ALTER TABLE public."IdeaStrings" ADD COLUMN IF NOT EXISTS board_id UUID REFERENCES public."IdeaBoards"(id) ON DELETE CASCADE;

-- 9.4 Indexes
CREATE INDEX IF NOT EXISTS idx_ideaboards_project ON public."IdeaBoards"(project_id);
CREATE INDEX IF NOT EXISTS idx_ideanotes_project ON public."IdeaNotes"(project_id);
CREATE INDEX IF NOT EXISTS idx_ideanotes_task ON public."IdeaNotes"(task_id);
CREATE INDEX IF NOT EXISTS idx_ideastrings_project ON public."IdeaStrings"(project_id);
CREATE INDEX IF NOT EXISTS idx_ideastrings_from ON public."IdeaStrings"(from_note_id);
CREATE INDEX IF NOT EXISTS idx_ideastrings_to ON public."IdeaStrings"(to_note_id);

-- 9.5 Row Level Security (RLS)
ALTER TABLE public."IdeaBoards" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."IdeaNotes" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."IdeaStrings" ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Team access IdeaBoards" ON public."IdeaBoards";
CREATE POLICY "Team access IdeaBoards" ON public."IdeaBoards"
    FOR ALL TO authenticated USING ((select auth.uid()) IS NOT NULL) WITH CHECK ((select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Team access IdeaNotes" ON public."IdeaNotes";
CREATE POLICY "Team access IdeaNotes" ON public."IdeaNotes"
    FOR ALL TO authenticated USING ((select auth.uid()) IS NOT NULL) WITH CHECK ((select auth.uid()) IS NOT NULL);

DROP POLICY IF EXISTS "Team access IdeaStrings" ON public."IdeaStrings";
CREATE POLICY "Team access IdeaStrings" ON public."IdeaStrings"
    FOR ALL TO authenticated USING ((select auth.uid()) IS NOT NULL) WITH CHECK ((select auth.uid()) IS NOT NULL);

-- 9.6 Setup Storage Bucket for Idea Board Attachments (50 MB cap, safe MIME allowlist)
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'idea-attachments',
    'idea-attachments',
    true,
    52428800,
    ARRAY[
        'image/png', 'image/jpeg', 'image/gif', 'image/webp', 'image/bmp', 'image/avif',
        'video/mp4', 'video/webm', 'video/ogg', 'video/quicktime',
        'audio/mpeg', 'audio/wav', 'audio/ogg',
        'application/pdf', 'text/plain', 'text/markdown', 'text/csv', 'application/json',
        'application/zip', 'application/x-7z-compressed', 'application/vnd.rar',
        'application/octet-stream'
    ]
)
ON CONFLICT (id) DO UPDATE SET
    public = true,
    file_size_limit = EXCLUDED.file_size_limit,
    allowed_mime_types = EXCLUDED.allowed_mime_types;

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



