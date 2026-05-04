# Task 036: Blog Content Marketing System

## Objective
Build a complete blog system with SEO-optimized content to drive organic traffic. Create 10 high-quality blog posts targeting specific long-tail keywords around OpenClaw, AI hosting, and BYOK (Bring Your Own Key) topics.

## Prerequisites
- [ ] Rails 8 application is running
- [ ] ActiveAdmin is configured
- [ ] Application layout and styling are set up
- [ ] Database is available

## Steps

### Step 1: Create Post Model and Migration
- [ ] Create `Post` model with fields:
  - `title` (string, required)
  - `slug` (string, required, unique, indexed)
  - `body` (text, markdown content)
  - `meta_description` (string, SEO)
  - `meta_keywords` (string, SEO)
  - `published_at` (datetime, nullable for drafts)
  - `author_name` (string)
  - `reading_time_minutes` (integer)
  - `featured` (boolean, default false)
- [ ] Add validations and slug generation
- [ ] Run migration

### Step 2: Add Markdown Support
- [ ] Add `redcarpet` gem to Gemfile
- [ ] Bundle install
- [ ] Create markdown rendering helper

### Step 3: Create Blog Controller and Routes
- [ ] Add blog routes: `GET /blog` (index), `GET /blog/:slug` (show)
- [ ] Create `BlogController` with index and show actions
- [ ] Filter to show only published posts (published_at <= now)

### Step 4: Create Blog Views
- [ ] Blog index view with card layout
- [ ] Blog show view with proper typography
- [ ] Mobile responsive design
- [ ] Use white + red (#ef4444) + slate (#64748b) color scheme

### Step 5: SEO Implementation
- [ ] Add SEO meta tags to blog show pages
- [ ] JSON-LD Article schema markup
- [ ] Open Graph tags
- [ ] Canonical URLs
- [ ] Update sitemap.xml to include blog posts

### Step 6: RSS Feed
- [ ] Create RSS feed at `/blog/feed.xml`
- [ ] Include title, description, link, publication date

### Step 7: Navigation Integration
- [ ] Add "Blog" link to main navigation
- [ ] Position appropriately in nav structure

### Step 8: ActiveAdmin Integration
- [ ] Create ActiveAdmin resource for Post management
- [ ] Enable rich text editing for body field
- [ ] Preview functionality

### Step 9: Create 10 SEO Blog Posts
Write and seed 10 blog posts (800-1500 words each):
- [ ] "How to Host Claude AI on Telegram — Complete Guide"
- [ ] "OpenClaw Hosting Made Simple — No DevOps Required"
- [ ] "ChatGPT vs Claude vs Gemini — Which AI Bot to Self-Host?"
- [ ] "Run Your Own AI Assistant for Under $50/Month"
- [ ] "BYOK Explained — Why Bring Your Own API Key Matters"
- [ ] "How to Set Up a Personal AI Bot on WhatsApp"
- [ ] "Why Managed AI Hosting Beats DIY Server Setup"
- [ ] "OpenClaw vs Running Your Own Server — Cost Comparison"
- [ ] "Top 5 Use Cases for Personal AI Assistants in 2026"
- [ ] "Getting Started with 1mins — Deploy Your AI Bot in 60 Seconds"

### Step 10: Performance and Production
- [ ] Test in production environment
- [ ] Restart Puma server
- [ ] Verify all SEO elements work correctly

## Test Cases

### Model Tests
- [ ] Post validation: title required
- [ ] Post validation: slug required and unique
- [ ] Post validation: body required
- [ ] Slug generation from title
- [ ] Published scope filters correctly
- [ ] Reading time calculation

### Controller Tests
- [ ] Blog index renders successfully
- [ ] Blog index shows only published posts
- [ ] Blog show renders with correct post
- [ ] Blog show 404s for unpublished posts
- [ ] Blog show 404s for non-existent slugs

### View Tests
- [ ] Blog index contains post cards
- [ ] Blog show contains proper SEO meta tags
- [ ] Blog show contains JSON-LD schema
- [ ] RSS feed renders valid XML
- [ ] RSS feed contains all published posts

### Integration Tests
- [ ] Navigation contains blog link
- [ ] Blog pages are mobile responsive
- [ ] SEO tags contain expected values
- [ ] At least 10 posts are seeded

## Success Criteria

### Functional Requirements
- [ ] Blog system fully functional with index and show pages
- [ ] All 10 blog posts are published and accessible
- [ ] Mobile responsive design matches app theme
- [ ] RSS feed validates and works correctly
- [ ] Navigation integration complete

### SEO Requirements
- [ ] Each post has unique title tag
- [ ] Each post has meta description (120-160 chars)
- [ ] Each post has meta keywords
- [ ] Each post has JSON-LD Article schema
- [ ] Each post has Open Graph tags
- [ ] Canonical URLs are correct
- [ ] Sitemap includes all blog posts

### Content Quality Requirements
- [ ] Each post is 800-1500 words
- [ ] Proper H2/H3 heading structure
- [ ] Natural keyword placement (not stuffed)
- [ ] Useful, informative content
- [ ] Written from 1mins.in brand perspective
- [ ] Target keywords integrated naturally

### Performance Requirements
- [ ] All tests pass
- [ ] Blog pages load quickly
- [ ] No N+1 queries
- [ ] Proper database indexing

## File Checklist

### Models
- [ ] `app/models/post.rb`

### Controllers
- [ ] `app/controllers/blog_controller.rb`

### Views
- [ ] `app/views/blog/index.html.erb`
- [ ] `app/views/blog/show.html.erb`
- [ ] `app/views/blog/feed.xml.erb`

### Admin
- [ ] `app/admin/posts.rb`

### Migrations
- [ ] `db/migrate/*_create_posts.rb`

### Seeds/Fixtures
- [ ] Blog posts in `db/seeds.rb` or migration

### Tests
- [ ] `spec/models/post_spec.rb`
- [ ] `spec/controllers/blog_controller_spec.rb`
- [ ] `spec/tasks/task_036_spec.rb`

### Routes
- [ ] Blog routes in `config/routes.rb`

### Configuration
- [ ] `redcarpet` gem in Gemfile