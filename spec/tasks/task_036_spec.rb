require 'rails_helper'

RSpec.describe "Task 036: Blog Content Marketing System", type: :feature do
  describe "Post model" do
    it "validates required fields" do
      post = Post.new
      expect(post).not_to be_valid
      expect(post.errors[:title]).to include("can't be blank")
      expect(post.errors[:slug]).to include("can't be blank")
      expect(post.errors[:body]).to include("can't be blank")
    end
    
    it "validates slug uniqueness" do
      existing_post = Post.create!(
        title: "Test Post",
        slug: "test-post",
        body: "Test content"
      )
      
      new_post = Post.new(
        title: "Another Test Post", 
        slug: "test-post",
        body: "Different content"
      )
      
      expect(new_post).not_to be_valid
      expect(new_post.errors[:slug]).to include("has already been taken")
    end
    
    it "generates slug from title when blank" do
      post = Post.new(
        title: "My Awesome Blog Post!",
        body: "Content here"
      )
      post.valid?
      expect(post.slug).to eq("my-awesome-blog-post")
    end
    
    it "calculates reading time" do
      # Create content with approximately 200 words (1 minute read)
      content = "word " * 200
      post = Post.new(
        title: "Test",
        slug: "test",
        body: content
      )
      post.save!
      expect(post.reading_time_minutes).to eq(1)
    end
    
    it "scopes published posts correctly" do
      published_post = Post.create!(
        title: "Published",
        slug: "published", 
        body: "Content",
        published_at: 1.hour.ago
      )
      
      future_post = Post.create!(
        title: "Future",
        slug: "future",
        body: "Content", 
        published_at: 1.hour.from_now
      )
      
      draft_post = Post.create!(
        title: "Draft",
        slug: "draft",
        body: "Content",
        published_at: nil
      )
      
      published = Post.published
      expect(published).to include(published_post)
      expect(published).not_to include(future_post)
      expect(published).not_to include(draft_post)
    end
    
    it "generates excerpt from body" do
      post = Post.new(
        title: "Test",
        body: "This is a long body of text that should be truncated when displayed as an excerpt on the blog index page."
      )
      
      excerpt = post.excerpt(20)
      expect(excerpt.length).to be <= 23 # includes "..."
      expect(excerpt).to include("This is a long")
    end
  end
  
  describe "Blog routes" do
    it "has correct blog routes" do
      expect(Rails.application.routes.recognize_path("/blog")).to include(controller: "blog", action: "index")
      expect(Rails.application.routes.recognize_path("/blog/test-post")).to include(controller: "blog", action: "show", slug: "test-post")
      expect(Rails.application.routes.recognize_path("/blog/feed.xml")).to include(controller: "blog", action: "feed")
    end
  end
  
  describe "Blog controller", type: :request do
    let!(:published_post) do
      Post.create!(
        title: "Published Post",
        slug: "published-post",
        body: "This is a published post",
        published_at: 1.hour.ago,
        author_name: "Test Author"
      )
    end
    
    let!(:draft_post) do
      Post.create!(
        title: "Draft Post", 
        slug: "draft-post",
        body: "This is a draft post",
        published_at: nil
      )
    end
    
    describe "GET #index" do
      it "renders successfully" do
        get blog_path
        expect(response).to have_http_status(:success)
      end
      
      it "shows only published posts" do
        get blog_path
        expect(response.body).to include(published_post.title)
        expect(response.body).not_to include(draft_post.title)
      end
      
      it "sets SEO variables" do
        get blog_path
        expect(response.body).to include("Blog")
        expect(response.body).to include("AI hosting")
      end
    end
    
    describe "GET #show" do
      it "renders published post successfully" do
        get blog_post_path(published_post)
        expect(response).to have_http_status(:success)
        expect(response.body).to include(published_post.title)
      end
      
      it "redirects when post not found" do
        get "/blog/non-existent"
        expect(response).to redirect_to(blog_path)
        expect(flash[:alert]).to eq("Post not found")
      end
      
      it "redirects when post is draft" do
        get blog_post_path(draft_post)
        expect(response).to redirect_to(blog_path) 
        expect(flash[:alert]).to eq("Post not found")
      end
      
      it "sets SEO variables for published post" do
        published_post.update!(meta_description: "Test meta description")
        get blog_post_path(published_post)
        
        expect(response.body).to include("Published Post")
        expect(response.body).to include("Test meta description")
        expect(response.body).to include("application/ld+json")
      end
    end
    
    describe "GET #feed" do
      it "renders XML successfully" do
        get "/blog/feed.xml"
        expect(response).to have_http_status(:success)
        expect(response.content_type).to include("application/xml")
      end
      
      it "includes published posts in feed" do
        get "/blog/feed.xml"
        expect(response.body).to include(published_post.title)
        expect(response.body).not_to include(draft_post.title)
      end
    end
  end
  
  describe "Blog views", type: :view do
    let!(:post) do
      Post.create!(
        title: "Test Blog Post",
        slug: "test-blog-post", 
        body: "# This is a test\n\nWith some content.",
        meta_description: "Test description",
        author_name: "Test Author",
        published_at: 1.hour.ago,
        reading_time_minutes: 5
      )
    end
    
    describe "blog/index" do
      before do
        assign(:posts, [post])
        assign(:featured_posts, [])
        assign(:page_title, "Blog — 1mins")
        assign(:meta_description, "Blog description")
      end
      
      it "renders blog index" do
        render template: "blog/index"
        expect(rendered).to include("Blog")
        expect(rendered).to include(post.title)
        expect(rendered).to include("Test Author")
      end
    end
    
    describe "blog/show" do
      before do
        assign(:post, post)
        assign(:page_title, "#{post.title} — 1mins Blog")
        assign(:meta_description, post.meta_description)
        assign(:canonical_url, "https://example.com/blog/#{post.slug}")
        assign(:json_ld, { "@type" => "Article" })
      end
      
      it "renders blog post" do
        render template: "blog/show"
        expect(rendered).to include(post.title)
        expect(rendered).to include("Test Author") 
        expect(rendered).to include("1 min read")
      end
      
      it "renders markdown content" do
        render template: "blog/show"
        expect(rendered).to include("<h1>This is a test</h1>")
        expect(rendered).to include("<p>With some content.</p>")
      end
    end
    
    describe "blog/feed" do
      before do
        assign(:posts, [post])
      end
      
      it "renders valid RSS XML" do
        render template: "blog/feed", formats: [:xml]
        expect(rendered).to include('<?xml version="1.0" encoding="UTF-8"?>')
        expect(rendered).to include("<rss version=\"2.0\"")
        expect(rendered).to include("<title>1mins Blog</title>")
        expect(rendered).to include(post.title)
      end
    end
  end
  
  describe "Navigation integration" do
    it "includes blog link in navigation for logged in users", type: :feature do
      user = User.create!(
        email: "test@example.com",
        first_name: "Test",
        last_name: "User",
        password: "password123"
      )
      
      login_as(user, scope: :user)
      visit root_path
      
      expect(page).to have_link("Blog", href: blog_path)
    end
    
    it "includes blog link for non-logged in users", type: :feature do
      visit root_path
      expect(page).to have_link("Blog", href: blog_path)
    end
  end
  
  describe "SEO implementation", type: :feature do
    let!(:post) do
      Post.create!(
        title: "SEO Test Post",
        slug: "seo-test-post",
        body: "Test content for SEO",
        meta_description: "This is a test meta description",
        meta_keywords: "test, seo, keywords",
        published_at: 1.hour.ago
      )
    end
    
    it "includes proper SEO tags on blog show page" do
      visit blog_post_path(post)
      
      # Check title tag
      expect(page).to have_title("SEO Test Post — 1mins Blog")
      
      # Check meta description
      expect(page).to have_css('meta[name="description"]', visible: false)
      
      # Check canonical URL
      expect(page).to have_css('link[rel="canonical"]', visible: false)
    end
  end
  
  describe "Blog post seeding" do
    let(:blog_seed_content) do
      Rails.root.glob("db/seeds_blog*.rb").sort.map { |path| File.read(path) }.join("\n")
    end

    it "has at least 10 blog posts" do
      expect(blog_seed_content.scan(/slug:/).count).to be >= 10
    end
    
    it "has posts with all required fields" do
      expect(blog_seed_content).to include("title:")
      expect(blog_seed_content).to include("slug:")
      expect(blog_seed_content).to include("body:")
    end
    
    it "has posts targeting specific keywords" do
      # Check for specific targeted posts
      expect(blog_seed_content).to include("how-to-host-claude-ai-on-telegram-complete-guide")
      expect(blog_seed_content).to include("openclaw-hosting-made-simple-no-devops-required")
      expect(blog_seed_content).to include("chatgpt-vs-claude-vs-gemini-ai-bot-comparison")
      expect(blog_seed_content).to include("byok-bring-your-own-api-key-explained")
    end
    
    it "has featured posts" do
      expect(blog_seed_content.scan(/featured: true/).count).to be >= 2
    end
  end
  
  describe "RSS feed functionality", type: :feature do
    let!(:post) do
      Post.create!(
        title: "RSS Test Post", 
        slug: "rss-test-post",
        body: "Content for RSS feed",
        published_at: 1.hour.ago
      )
    end
    
    it "provides valid RSS feed" do
      visit "/blog/feed.xml"
      
      expect(page.response_headers['Content-Type']).to include('application/xml')
      expect(page.body).to include('<?xml version="1.0" encoding="UTF-8"?>')
      expect(page.body).to include(post.title)
    end
  end
  
  describe "ActiveAdmin integration" do
    it "has Post admin resource configured" do
      resources = ActiveAdmin.application.namespaces[:admin].resources
      expect(resources[Post]).to be_present
    end
  end
  
  describe "Markdown rendering" do
    let(:post) do
      Post.create!(
        title: "Markdown Test",
        slug: "markdown-test",
        body: "# Heading\n\n**Bold text**\n\n- List item\n\n```ruby\ncode block\n```",
        published_at: 1.hour.ago
      )
    end
    
    it "renders markdown to HTML correctly", type: :feature do
      visit blog_post_path(post)
      
      expect(page).to have_css("h1", text: "Heading")
      expect(page).to have_css("strong", text: "Bold text")  
      expect(page).to have_css("li", text: "List item")
      expect(page).to have_css("code", text: "code block")
    end
  end
end
