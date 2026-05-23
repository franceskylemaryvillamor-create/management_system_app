# Budget Management Setup Instructions

## Database Setup

The budget management feature requires two additional tables that are not in the current schema:

1. **budget_settings** - Stores the total allocated budget
2. **transactions** - Stores income and expense transactions

### Steps to Add Missing Tables:

1. Open your Supabase project dashboard
2. Go to the SQL Editor
3. Copy and paste the contents of `supabase_migration.sql`
4. Run the SQL script

### What the Migration Does:

- Creates `budget_settings` table for total budget tracking
- Creates `transactions` table for income/expense entries
- Adds necessary indexes for performance
- Disables Row Level Security (for development)
- Inserts default budget settings

### After Running Migration:

The app's Budget Management page will now:
- Load total budget from `budget_settings` table
- Load income/expenses from `transactions` table
- Save new transactions to Supabase
- Sync with local storage for offline access

### Budget Data Structure:

**budget_settings:**
- `id` - Primary key
- `total_budget` - Total allocated budget amount
- `created_at` - Creation timestamp
- `updated_at` - Last update timestamp

**transactions:**
- `id` - Primary key
- `amount` - Transaction amount
- `description` - Transaction description
- `category` - Category (Donation, Grant, Supplies, etc.)
- `project` - Linked project name (optional)
- `receipt_number` - Receipt number (optional)
- `date` - Transaction date
- `status` - Pending/Approved/Rejected
- `type` - Income or Expense
- `created_by` - User who created the transaction
- `created_at` - Creation timestamp

### Transaction Flow:

1. Treasurer creates income/expense transaction (status: Pending)
2. Chairman reviews and approves/rejects transaction
3. Approved transactions are included in budget calculations
4. Current balance = Total Budget + Total Income - Total Expenses
