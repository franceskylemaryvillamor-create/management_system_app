# Supabase Storage Setup for File Reading

## 1. Create Storage Bucket

1. Go to your Supabase project dashboard
2. Navigate to **Storage** in the left sidebar
3. Click **Create Bucket**
4. Set bucket name as: `documents`
5. Make it **Public** if you want direct URL access (optional)
6. Click **Create Bucket**

## 2. Upload Test Files

1. Click on the `documents` bucket
2. Upload some test files:
   - PDF files (.pdf)
   - Word documents (.docx)
   - Images (.jpg, .jpeg, .png)

## 3. Set Bucket Policies (if needed)

If you made the bucket private, you'll need to set up Row Level Security (RLS) policies:

```sql
-- Allow authenticated users to read files
CREATE POLICY "Allow authenticated users to read files" ON storage.objects
FOR SELECT USING (auth.role() = 'authenticated' AND bucket_id = 'documents');

-- Allow authenticated users to upload files (optional)
CREATE POLICY "Allow authenticated users to upload files" ON storage.objects
FOR INSERT WITH CHECK (auth.role() = 'authenticated' AND bucket_id = 'documents');
```

## 4. Test the Integration

1. Run your Flutter app
2. Navigate to the Files tab (last icon in bottom navigation)
3. You should see your uploaded files listed
4. Tap on any file to view it

## Supported File Types

- **PDF**: Viewed inline using Syncfusion PDF viewer
- **Images (JPG, PNG)**: Displayed with zoom/pan capabilities
- **Word Documents (DOCX)**: Opens with external app (requires Word or compatible app)

## File Caching

Files are automatically cached locally after first download to improve performance and reduce bandwidth usage.