require 'rails_helper'

RSpec.describe Post, type: :model do
  describe "validations" do
    subject { Post.new(title: "Test", slug: "test", body: "Body") }
    
    it { should validate_presence_of(:title) }
      it "requires a slug when one cannot be generated" do
        post = described_class.new(title: nil, slug: nil, body: "Body")

        expect(post).not_to be_valid
        expect(post.errors[:slug]).to include("can't be blank")
      end
    it { should validate_presence_of(:body) }
    it { should validate_uniqueness_of(:slug) }
    it { should validate_length_of(:meta_description).is_at_most(160) }
  end
  
  describe "callbacks" do
    describe "slug generation" do
      it "generates slug from title when slug is blank" do
        post = Post.new(title: "My Great Blog Post!", body: "Content")
        post.valid?
        expect(post.slug).to eq("my-great-blog-post")
      end
      
      it "handles special characters in title" do
        post = Post.new(title: "Hello, World & More!", body: "Content") 
        post.valid?
        expect(post.slug).to eq("hello-world-more")
      end
      
      it "ensures slug uniqueness" do
        existing = Post.create!(title: "Test", slug: "test-post", body: "Content")
        
        new_post = Post.new(title: "Test Post", body: "New content")
        new_post.valid?
        expect(new_post.slug).to eq("test-post-1")
      end
      
      it "doesn't regenerate slug if already present" do
        post = Post.new(title: "Test Title", slug: "custom-slug", body: "Content")
        post.valid?
        expect(post.slug).to eq("custom-slug")
      end
    end
    
    describe "reading time calculation" do
      it "calculates reading time based on word count" do
        content = "word " * 400 # 400 words = 2 minutes at 200 wpm
        post = Post.create!(title: "Test", slug: "test", body: content)
        expect(post.reading_time_minutes).to eq(2)
      end
      
      it "rounds up partial minutes" do
        content = "word " * 250 # 250 words = 1.25 minutes, should round to 2
        post = Post.create!(title: "Test", slug: "test", body: content)
        expect(post.reading_time_minutes).to eq(2)
      end
      
      it "has minimum of 1 minute" do
        post = Post.create!(title: "Test", slug: "test", body: "Short")
        expect(post.reading_time_minutes).to eq(1)
      end
    end
  end
  
  describe "scopes" do
    let!(:published_post) do
      Post.create!(
        title: "Published",
        slug: "published",
        body: "Content",
        published_at: 1.hour.ago
      )
    end
    
    let!(:future_post) do
      Post.create!(
        title: "Future",
        slug: "future", 
        body: "Content",
        published_at: 1.hour.from_now
      )
    end
    
    let!(:draft_post) do
      Post.create!(
        title: "Draft",
        slug: "draft",
        body: "Content",
        published_at: nil
      )
    end
    
    let!(:featured_post) do
      Post.create!(
        title: "Featured",
        slug: "featured",
        body: "Content", 
        published_at: 1.hour.ago,
        featured: true
      )
    end
    
    describe ".published" do
      it "includes posts published in the past" do
        expect(Post.published).to include(published_post)
      end
      
      it "excludes future posts" do
        expect(Post.published).not_to include(future_post)
      end
      
      it "excludes draft posts" do
        expect(Post.published).not_to include(draft_post)
      end
    end
    
    describe ".featured" do
      it "includes featured posts" do
        expect(Post.featured).to include(featured_post)
      end
      
      it "excludes non-featured posts" do
        expect(Post.featured).not_to include(published_post)
      end
    end
    
    describe ".by_published_date" do
      let!(:newer_post) do
        Post.create!(
          title: "Newer",
          slug: "newer",
          body: "Content",
          published_at: 30.minutes.ago
        )
      end
      
      it "orders posts by published date descending" do
        posts = Post.published.by_published_date
        expect(posts.first).to eq(newer_post)
        expect(posts.last).to eq(published_post)
      end
    end
  end
  
  describe "instance methods" do
    let(:post) do
      Post.new(
        title: "Test Post",
        slug: "test-post",
        body: "This is a long body of text that should be truncated when displayed as an excerpt.",
        published_at: 1.hour.ago
      )
    end
    
    describe "#published?" do
      it "returns true for published posts" do
        expect(post.published?).to be true
      end
      
      it "returns false for future posts" do
        post.published_at = 1.hour.from_now
        expect(post.published?).to be false
      end
      
      it "returns false for drafts" do
        post.published_at = nil
        expect(post.published?).to be false
      end
    end
    
    describe "#draft?" do
      it "returns false for published posts" do
        expect(post.draft?).to be false
      end
      
      it "returns true for drafts" do
        post.published_at = nil
        expect(post.draft?).to be true
      end
    end
    
    describe "#excerpt" do
      it "returns excerpt with default limit" do
        excerpt = post.excerpt
        expect(excerpt.length).to be <= 153 # 150 + "..."
        expect(excerpt).to include("This is a long body")
      end
      
      it "respects custom limit" do
        excerpt = post.excerpt(20)
        expect(excerpt.length).to be <= 23 # 20 + "..."
        expect(excerpt).to include("This is a long")
      end
      
      it "removes markdown formatting" do
        post.body = "# Heading\n\n**Bold** and *italic* text with [link](url)"
        excerpt = post.excerpt
        expect(excerpt).not_to include("#")
        expect(excerpt).not_to include("**")
        expect(excerpt).not_to include("*") 
        expect(excerpt).not_to include("[")
        expect(excerpt).not_to include("]")
      end
    end
    
    describe "#to_param" do
      it "returns slug for URL generation" do
        expect(post.to_param).to eq("test-post")
      end
    end
  end
  
  describe "defaults" do
    it "sets featured to false by default" do
      post = Post.create!(title: "Test", slug: "test", body: "Content")
      expect(post.featured).to be false
    end
  end
end
