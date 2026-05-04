class BlogController < ApplicationController
  before_action :set_post, only: [:show]
  
  def index
    @posts = Post.published.by_published_date.limit(50)
    @featured_posts = Post.published.featured.by_published_date.limit(3)
    
    # SEO
    @page_title = "Blog — 1mins"
    @meta_description = "Learn about AI hosting, OpenClaw, BYOK, and personal AI assistants. Tutorials, comparisons, and guides for deploying your own AI bots."
    @meta_keywords = "AI hosting, OpenClaw, BYOK, AI bot tutorial, Claude hosting, ChatGPT hosting, personal AI assistant"
  end
  
  def show
    # SEO from post data
    @page_title = "#{@post.title} — 1mins Blog"
    @meta_description = @post.meta_description.presence || @post.excerpt(155)
    @meta_keywords = @post.meta_keywords
    @canonical_url = blog_post_url(@post)
    
    # JSON-LD structured data
    @json_ld = {
      "@context" => "https://schema.org",
      "@type" => "Article",
      "headline" => @post.title,
      "description" => @meta_description,
      "author" => {
        "@type" => "Person",
        "name" => @post.author_name || "1mins Team"
      },
      "publisher" => {
        "@type" => "Organization",
        "name" => "1mins",
        "url" => "https://1mins.in"
      },
      "datePublished" => @post.published_at&.iso8601,
      "dateModified" => @post.updated_at&.iso8601,
      "url" => @canonical_url,
      "mainEntityOfPage" => @canonical_url
    }
  end
  
  def feed
    @posts = Post.published.by_published_date.limit(20)
    
    respond_to do |format|
      format.xml { render layout: false }
    end
  end
  
  private
  
  def set_post
    @post = Post.published.find_by!(slug: params[:slug])
  rescue ActiveRecord::RecordNotFound
    redirect_to blog_path, alert: "Post not found"
  end
end