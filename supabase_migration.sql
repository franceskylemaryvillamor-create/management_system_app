-- Add missing tables for budget management

-- BUDGET SETTINGS TABLE (for total allocated budget)
CREATE TABLE IF NOT EXISTS budget_settings (
    id SERIAL PRIMARY KEY,
    total_budget DECIMAL(15,2) DEFAULT 0.00,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- TRANSACTIONS TABLE (for income and expenses)
CREATE TABLE IF NOT EXISTS transactions (
    id SERIAL PRIMARY KEY,
    amount DECIMAL(15,2) NOT NULL,
    description TEXT NOT NULL,
    category VARCHAR(100) NOT NULL,
    project VARCHAR(100),
    receipt_number VARCHAR(100),
    date DATE NOT NULL,
    status VARCHAR(20) DEFAULT 'Pending' CHECK (status IN ('Pending', 'Approved', 'Rejected')),
    type VARCHAR(20) NOT NULL CHECK (type IN ('Income', 'Expense')),
    created_by INTEGER REFERENCES users(id),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Create indexes
CREATE INDEX IF NOT EXISTS idx_transactions_status ON transactions(status);
CREATE INDEX IF NOT EXISTS idx_transactions_type ON transactions(type);
CREATE INDEX IF NOT EXISTS idx_transactions_date ON transactions(date);
CREATE INDEX IF NOT EXISTS idx_transactions_project ON transactions(project);

-- Disable RLS for development
ALTER TABLE budget_settings DISABLE ROW LEVEL SECURITY;
ALTER TABLE transactions DISABLE ROW LEVEL SECURITY;

-- Insert default budget settings if not exists
INSERT INTO budget_settings (total_budget)
VALUES (0.00)
ON CONFLICT DO NOTHING;
