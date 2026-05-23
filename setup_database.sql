-- SK Management App Database Setup
-- Run this in your Supabase SQL Editor

-- 1. Create projects table
CREATE TABLE IF NOT EXISTS projects (
    id SERIAL PRIMARY KEY,
    name VARCHAR(255) NOT NULL,
    start_date DATE,
    end_date DATE,
    details TEXT,
    status VARCHAR(50) DEFAULT 'Planned',
    filename VARCHAR(255),
    approved_by_sk_chairman BOOLEAN DEFAULT false,
    sk_approval VARCHAR(50) DEFAULT 'Pending',
    approved_at TIMESTAMP WITH TIME ZONE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 2. Create reports table
CREATE TABLE IF NOT EXISTS reports (
    id SERIAL PRIMARY KEY,
    type VARCHAR(255) NOT NULL,
    reported_for VARCHAR(255) NOT NULL,
    notes TEXT,
    filename VARCHAR(255),
    created_by INTEGER,
    uploaded_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 3. Create logbook table
CREATE TABLE IF NOT EXISTS logbook (
    id SERIAL PRIMARY KEY,
    first_name VARCHAR(100) NOT NULL,
    middle_name VARCHAR(100),
    last_name VARCHAR(100) NOT NULL,
    sitio VARCHAR(100),
    time_in VARCHAR(20),
    time_out VARCHAR(20),
    date DATE NOT NULL,
    concern TEXT,
    evidence_files TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 4. Create sitios table
CREATE TABLE IF NOT EXISTS sitios (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 5. Insert default sitios
INSERT INTO sitios (name) VALUES
('Asana'), ('Yakal'), ('Bamboo'), ('Mahogany'), ('Narra'),
('Molave'), ('Ipil'), ('Talisay'), ('Banaba'), ('Kamagong')
ON CONFLICT (name) DO NOTHING;

-- 6. Create budgets table
CREATE TABLE IF NOT EXISTS budgets (
    id SERIAL PRIMARY KEY,
    name VARCHAR(255) NOT NULL DEFAULT 'Main Budget',
    total_amount DECIMAL(15,2) DEFAULT 0.00,
    current_balance DECIMAL(15,2) DEFAULT 0.00,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 7. Create budget_entries table
CREATE TABLE IF NOT EXISTS budget_entries (
    id SERIAL PRIMARY KEY,
    budget_id INTEGER REFERENCES budgets(id),
    entry_type VARCHAR(20) NOT NULL CHECK (entry_type IN ('increase', 'decrease')),
    amount DECIMAL(15,2) NOT NULL,
    description TEXT NOT NULL,
    entry_date DATE NOT NULL,
    status VARCHAR(20) DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
    evidence_filename VARCHAR(255),
    project_id INTEGER,
    approved_by INTEGER,
    approved_at TIMESTAMP WITH TIME ZONE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 8. Create monthly_financial_reports table
CREATE TABLE IF NOT EXISTS monthly_financial_reports (
    id SERIAL PRIMARY KEY,
    month_year VARCHAR(7) NOT NULL,
    opening_balance DECIMAL(15,2) DEFAULT 0.00,
    total_income DECIMAL(15,2) DEFAULT 0.00,
    total_expenses DECIMAL(15,2) DEFAULT 0.00,
    closing_balance DECIMAL(15,2) DEFAULT 0.00,
    notes TEXT,
    filename VARCHAR(255),
    created_by INTEGER,
    uploaded_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 9. Disable RLS for development (enable in production)
ALTER TABLE projects DISABLE ROW LEVEL SECURITY;
ALTER TABLE reports DISABLE ROW LEVEL SECURITY;
ALTER TABLE logbook DISABLE ROW LEVEL SECURITY;
ALTER TABLE sitios DISABLE ROW LEVEL SECURITY;
ALTER TABLE budgets DISABLE ROW LEVEL SECURITY;
ALTER TABLE budget_entries DISABLE ROW LEVEL SECURITY;
ALTER TABLE monthly_financial_reports DISABLE ROW LEVEL SECURITY;

-- 10. Create helper functions for table creation
CREATE OR REPLACE FUNCTION create_projects_table_if_not_exists()
RETURNS void AS $$
BEGIN
    -- This function is called by the app to ensure tables exist
    -- The actual table creation is handled above
    RETURN;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION create_reports_table_if_not_exists()
RETURNS void AS $$
BEGIN
    -- This function is called by the app to ensure tables exist
    -- The actual table creation is handled above
    RETURN;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION create_logbook_table_if_not_exists()
RETURNS void AS $$
BEGIN
    -- This function is called by the app to ensure tables exist
    -- The actual table creation is handled above
    RETURN;
END;
$$ LANGUAGE plpgsql;

-- 11. Insert sample data for testing (optional)
INSERT INTO budgets (name, total_amount, current_balance) VALUES
('Main Budget', 50000.00, 50000.00)
ON CONFLICT DO NOTHING;

-- Success message
SELECT 'Database setup completed successfully!' as message;