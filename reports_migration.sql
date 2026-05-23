-- Add missing columns to reports table

-- Add status column
ALTER TABLE reports 
ADD COLUMN IF NOT EXISTS status VARCHAR(50) DEFAULT 'Draft';

-- Add linked_projects column (stores JSON array of project names)
ALTER TABLE reports 
ADD COLUMN IF NOT EXISTS linked_projects TEXT;

-- Create index for status
CREATE INDEX IF NOT EXISTS idx_reports_status ON reports(status);
