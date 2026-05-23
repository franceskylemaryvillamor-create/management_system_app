from flask import Flask, render_template, request, redirect, url_for, flash, session, send_from_directory, abort, jsonify
from functools import wraps
from datetime import datetime, date as date_module, timedelta
import os
from werkzeug.utils import secure_filename
from collections import defaultdict
from decimal import Decimal
import math
from supabase import create_client, Client
from dotenv import load_dotenv

# Load environment variables
load_dotenv()

# --- Config ---
BASE_DIR = os.path.dirname(os.path.abspath(__file__))

app = Flask(__name__)
app.secret_key = os.environ.get('SECRET_KEY', 'your-secret-key-here')
app.static_folder = 'static'

# --- Supabase Configuration ---
SUPABASE_URL = os.environ.get('SUPABASE_URL', 'https://vrtkjoffsbgfzpkelyxh.supabase.co')
SUPABASE_KEY = os.environ.get('SUPABASE_KEY', 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InZydGtqb2Zmc2JnZnpwa2VseXhoIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjUxNzE5NDksImV4cCI6MjA4MDc0Nzk0OX0.5qFthbgIm4XEZC_c9yqWXgsvbd7PtA9RmYf2582v8dg')
SUPABASE_SERVICE_KEY = os.environ.get('SUPABASE_SERVICE_KEY', 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InZydGtqb2Zmc2JnZnpwa2VseXhoIiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImlhdCI6MTc2NTE3MTk0OSwiZXhwIjoyMDgwNzQ3OTQ5fQ.PAY24rwLf8xz3X97dkSYkJ145hF4d5uJG8EBhnSAu9s')

# Initialize Supabase client
try:
    supabase: Client = create_client(SUPABASE_URL, SUPABASE_KEY)
    print("✅ Supabase connected successfully!")
except Exception as e:
    print(f"❌ Supabase connection failed: {e}")
    supabase = None

# Pagination config
ITEMS_PER_PAGE = 10

# Upload directories
UPLOAD_BASE = os.path.join(app.static_folder, 'uploads')
PROJECT_UPLOADS = os.path.join(UPLOAD_BASE, 'projects')
REPORT_UPLOADS = os.path.join(UPLOAD_BASE, 'reports')
LOGBOOK_EVIDENCE_UPLOADS = os.path.join(UPLOAD_BASE, 'logbook_evidence')
BUDGET_EVIDENCE_UPLOADS = os.path.join(UPLOAD_BASE, 'budget_evidence')
os.makedirs(PROJECT_UPLOADS, exist_ok=True)
os.makedirs(REPORT_UPLOADS, exist_ok=True)
os.makedirs(LOGBOOK_EVIDENCE_UPLOADS, exist_ok=True)
os.makedirs(BUDGET_EVIDENCE_UPLOADS, exist_ok=True)

ALLOWED_EXTENSIONS = {'pdf', 'doc', 'docx', 'jpg', 'jpeg', 'png', 'xlsx', 'csv'}

# --- Helper function to parse datetime strings ---
def parse_datetime(date_str):
    """Safely parse datetime strings from various formats"""
    if not date_str:
        return None
    
    if isinstance(date_str, datetime):
        return date_str
    
    if isinstance(date_str, date_module):
        return datetime.combine(date_str, datetime.min.time())
    
    try:
        # Try ISO format first
        return datetime.fromisoformat(date_str.replace('Z', '+00:00'))
    except ValueError:
        try:
            # Try common date formats
            for fmt in ('%Y-%m-%d %H:%M:%S', '%Y-%m-%dT%H:%M:%S', '%Y-%m-%d'):
                try:
                    return datetime.strptime(date_str, fmt)
                except ValueError:
                    continue
        except Exception:
            pass
    
    return None

# --- Supabase Helper Functions ---
def execute_query(table, action='select', filters=None, data=None, order_by=None, limit=None, offset=None):
    """Execute Supabase queries"""
    try:
        query = supabase.table(table)
        
        if filters:
            for key, value in filters.items():
                if value is not None:
                    query = query.eq(key, value)
        
        if order_by:
            if isinstance(order_by, tuple):
                column, ascending = order_by
                if ascending:
                    query = query.order(column)
                else:
                    query = query.order(column, desc=True)
            elif isinstance(order_by, str):
                query = query.order(order_by, desc=True)
        
        if action == 'select':
            if limit:
                query = query.limit(limit)
            if offset is not None:
                # Supabase range is inclusive, so we need offset to offset+limit-1
                query = query.range(offset, offset + limit - 1 if limit else offset)
            result = query.execute()
            return result
        elif action == 'insert':
            result = supabase.table(table).insert(data).execute()
            return result
        elif action == 'update':
            if 'id' in data:
                return supabase.table(table).update(data).eq('id', data['id']).execute()
            elif filters and 'id' in filters:
                return supabase.table(table).update(data).eq('id', filters['id']).execute()
        elif action == 'delete':
            if filters and 'id' in filters:
                return supabase.table(table).delete().eq('id', filters['id']).execute()
    except Exception as e:
        print(f"Supabase query error for table {table}: {e}")
        # Return empty result
        class EmptyResult:
            data = []
            count = 0
        return EmptyResult()

def fetch_one(table, filters=None):
    """Fetch a single row"""
    try:
        query = supabase.table(table).select('*')
        if filters:
            for key, value in filters.items():
                if value is not None:
                    query = query.eq(key, value)
        result = query.limit(1).execute()
        return result.data[0] if result.data and len(result.data) > 0 else None
    except Exception as e:
        print(f"Error fetching one from {table}: {e}")
        return None

def fetch_all(table, filters=None, order_by=None, limit=None, offset=None):
    """Fetch multiple rows with proper Supabase syntax"""
    try:
        query = supabase.table(table).select('*')
        
        if filters:
            for key, value in filters.items():
                if value is not None:
                    query = query.eq(key, value)
        
        if order_by:
            if isinstance(order_by, tuple):
                column, ascending = order_by
                if ascending:
                    query = query.order(column)
                else:
                    query = query.order(column, desc=True)
            elif isinstance(order_by, str):
                query = query.order(order_by, desc=True)
        
        if limit:
            query = query.limit(limit)
        if offset is not None:
            # Supabase range is inclusive: range(start, end)
            end = offset + limit - 1 if limit else offset
            query = query.range(offset, end)
        
        result = query.execute()
        return result.data if result.data else []
    except Exception as e:
        print(f"Error fetching all from {table}: {e}")
        return []

def insert_data(table, data):
    """Insert data and return the inserted record"""
    try:
        result = supabase.table(table).insert(data).execute()
        if result.data and len(result.data) > 0:
            print(f"✅ Inserted into {table}, ID: {result.data[0].get('id')}")
            return result.data[0]
        else:
            print(f"⚠️ No data returned from insert into {table}")
            return None
    except Exception as e:
        print(f"❌ Error inserting data into {table}: {e}")
        return None

def update_data(table, id_value, data):
    """Update data by ID"""
    try:
        result = supabase.table(table).update(data).eq('id', id_value).execute()
        if result.data and len(result.data) > 0:
            print(f"✅ Updated {table} ID {id_value}")
            return result.data[0]
        else:
            print(f"⚠️ No data returned from update {table} ID {id_value}")
            return None
    except Exception as e:
        print(f"❌ Error updating data in {table}: {e}")
        return None

def delete_data(table, id_value):
    """Delete data by ID"""
    try:
        supabase.table(table).delete().eq('id', id_value).execute()
        print(f"✅ Deleted from {table} ID {id_value}")
        return True
    except Exception as e:
        print(f"❌ Error deleting from {table}: {e}")
        return False

def count_rows(table, filters=None):
    """Count rows in a table"""
    try:
        query = supabase.table(table).select('id', count='exact')
        if filters:
            for key, value in filters.items():
                if value is not None:
                    query = query.eq(key, value)
        result = query.execute()
        return result.count if hasattr(result, 'count') and result.count is not None else 0
    except Exception as e:
        print(f"❌ Error counting rows in {table}: {e}")
        return 0

# --- Helpers ---
def allowed_file(filename):
    return '.' in filename and filename.rsplit('.', 1)[1].lower() in ALLOWED_EXTENSIONS

def login_required(role=None):
    def decorator(f):
        @wraps(f)
        def wrapped(*args, **kwargs):
            if 'user' not in session:
                return redirect(url_for('login'))
            if role and session['user']['role'] != role and session['user']['role'] != 'super_admin':
                flash('Access denied', 'danger')
                return redirect(url_for('index'))
            return f(*args, **kwargs)
        return wrapped
    return decorator

# --- LOGIN ---
@app.route('/login', methods=['GET', 'POST'])
def login():
    if request.method == 'POST':
        username = request.form.get('username', '').strip()
        password = request.form.get('password', '').strip()
        
        try:
            # Query user by username
            result = supabase.table('users').select('*').eq('username', username).execute()
            
            if result.data and len(result.data) > 0:
                user = result.data[0]
                
                # Check password
                if user['password'] == password:
                    session['user'] = {
                        'id': user['id'],
                        'username': user['username'],
                        'fullname': user['fullname'],
                        'role': user['role']
                    }
                    return jsonify({'success': True, 'message': f"Welcome, {user['fullname']}"})
                else:
                    return jsonify({'success': False, 'message': 'Invalid credentials'})
            else:
                return jsonify({'success': False, 'message': 'Invalid credentials'})
                
        except Exception as e:
            print(f"Login error: {e}")
            return jsonify({'success': False, 'message': 'Login error occurred'})
            
    return jsonify({'success': False, 'message': 'Method not allowed'})

@app.route('/health')
def health_check():
    try:
        supabase.table('users').select('id').limit(1).execute()
        return jsonify({'status': 'connected', 'database': 'supabase'})
    except Exception as e:
        return jsonify({'status': 'error', 'message': str(e)}), 500

if __name__ == '__main__':
    app.run(debug=True, port=5001)
