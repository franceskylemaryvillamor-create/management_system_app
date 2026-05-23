-- Supabase Database Schema for SK Management System
-- Run these SQL commands in your Supabase SQL editor

-- 1. SK Officials Table
CREATE TABLE IF NOT EXISTS sk_officials (
    id SERIAL PRIMARY KEY,
    name VARCHAR(255) NOT NULL,
    role VARCHAR(100) NOT NULL,
    image_path VARCHAR(500),
    position_order INTEGER DEFAULT 0,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Insert default SK officials data
INSERT INTO sk_officials (name, role, image_path, position_order) VALUES
('Hon. Mikayla Cara S. Ramos', 'SK Councilor', 'assets/carousel/sk1.jpg', 1),
('Hon. John Lloyd M. Lumidao', 'SK Councilor', 'assets/carousel/sk2.jpg', 2),
('Hon. Mark Jem V. Palomaria', 'SK Councilor', 'assets/carousel/sk3.jpg', 3),
('Hon. Jenerose J. Evangelio', 'SK Councilor', 'assets/carousel/sk4.jpg', 4),
('Hon. John Rovic P. Patino', 'SK Councilor', 'assets/carousel/sk5.jpg', 5),
('Hon. Princess Joy T. Tuazon', 'SK Councilor', 'assets/carousel/sk6.jpg', 6),
('Ms. Zaira Jean J. Pabellon', 'SK Treasurer', 'assets/carousel/sk7.jpg', 7),
('Ms. Jewelyn S. Guico', 'Secretary', 'assets/carousel/sk8.jpg', 8);

-- 2. Sitios Table
CREATE TABLE IF NOT EXISTS sitios (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Insert default sitios data
INSERT INTO sitios (name) VALUES
('Asana'), ('Yakal'), ('Bamboo'), ('Mahogany'), ('Narra'),
('Molave'), ('Ipil'), ('Talisay'), ('Banaba'), ('Kamagong');

-- 3. Enable Row Level Security (RLS) for public access
ALTER TABLE sk_officials ENABLE ROW LEVEL SECURITY;
ALTER TABLE sitios ENABLE ROW LEVEL SECURITY;

-- 4. Create policies for public read access
CREATE POLICY "Allow public read access on sk_officials" ON sk_officials FOR SELECT USING (true);
CREATE POLICY "Allow public read access on sitios" ON sitios FOR SELECT USING (true);

-- 5. Grant permissions for anon role
GRANT SELECT ON sk_officials TO anon;
GRANT SELECT ON sitios TO anon;

-- Note: The following tables should already exist from previous setup:
-- - users (for authentication)
-- - projects (for project management)
-- - reports (for reports management)
-- - budgets (for budget management)
-- - budget_entries (for budget transactions)
-- - monthly_financial_reports (for financial reports)
-- - logbook (for logbook entries)