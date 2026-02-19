class OgImagesController < ApplicationController
  # GET /blog/:slug/og.png
  # Serves a branded SVG OG image for blog posts
  # Social platforms that need PNG will use the pre-generated cached version

  def show
    @post = Post.find_by!(slug: params[:slug])
    
    # Check for pre-generated PNG first
    png_path = Rails.root.join("public", "og", "#{@post.slug}.png")
    if File.exist?(png_path)
      send_file png_path, type: "image/png", disposition: "inline"
      return
    end

    # Serve SVG (works in browsers, RSS readers, and as fallback)
    svg = render_og_svg(@post)
    
    # Cache SVG too
    svg_dir = Rails.root.join("public", "og")
    FileUtils.mkdir_p(svg_dir)
    File.write(svg_dir.join("#{@post.slug}.svg"), svg)
    
    send_data svg, type: "image/svg+xml", disposition: "inline"
  rescue ActiveRecord::RecordNotFound
    head :not_found
  end

  private

  def render_og_svg(post)
    title_lines = word_wrap(post.title, 30)
    author = escape_xml(post.author_name || "1mins.in")
    reading_time = "#{post.reading_time_minutes || 5} min read"
    
    title_y_start = case title_lines.length
                    when 1 then 300
                    when 2 then 260
                    else 230
                    end
    
    title_svg = title_lines.each_with_index.map { |line, i|
      %(<text x="80" y="#{title_y_start + (i * 62)}" font-family="'Segoe UI', system-ui, -apple-system, sans-serif" font-size="46" font-weight="700" fill="#1e293b">#{escape_xml(line)}</text>)
    }.join("\n    ")

    divider_y = title_y_start + (title_lines.length * 62) + 20

    <<~SVG
      <svg width="1200" height="630" xmlns="http://www.w3.org/2000/svg">
        <defs>
          <linearGradient id="bg" x1="0%" y1="0%" x2="100%" y2="100%">
            <stop offset="0%" style="stop-color:#ffffff"/>
            <stop offset="100%" style="stop-color:#f8fafc"/>
          </linearGradient>
          <pattern id="dots" width="30" height="30" patternUnits="userSpaceOnUse">
            <circle cx="2" cy="2" r="1" fill="#e2e8f0"/>
          </pattern>
        </defs>

        <!-- Background -->
        <rect width="1200" height="630" fill="url(#bg)"/>
        <rect width="1200" height="630" fill="url(#dots)" opacity="0.5"/>
        
        <!-- Red accent bars -->
        <rect width="1200" height="5" fill="#ef4444"/>
        <rect x="0" y="625" width="1200" height="5" fill="#ef4444"/>
        <rect x="0" y="0" width="5" height="630" fill="#ef4444"/>
        
        <!-- Brand -->
        <text x="80" y="90" font-family="'Segoe UI', system-ui, sans-serif" font-size="32" font-weight="800" fill="#ef4444">1mins.in</text>
        <text x="252" y="90" font-family="'Segoe UI', system-ui, sans-serif" font-size="22" fill="#94a3b8" font-weight="400">/ blog</text>
        
        <!-- Decorative elements -->
        <rect x="1060" y="40" width="80" height="80" rx="16" fill="#ef4444" opacity="0.06"/>
        <rect x="1000" y="70" width="40" height="40" rx="8" fill="#ef4444" opacity="0.04"/>
        <rect x="1080" y="500" width="60" height="60" rx="12" fill="#ef4444" opacity="0.06"/>
        
        <!-- Title -->
        #{title_svg}
        
        <!-- Red divider -->
        <rect x="80" y="#{divider_y}" width="120" height="4" rx="2" fill="#ef4444"/>
        
        <!-- Author + meta -->
        <text x="80" y="510" font-family="'Segoe UI', system-ui, sans-serif" font-size="20" fill="#64748b" font-weight="500">#{author}</text>
        <circle cx="#{80 + (author.length * 10) + 20}" cy="504" r="3" fill="#cbd5e1"/>
        <text x="#{80 + (author.length * 10) + 34}" y="510" font-family="'Segoe UI', system-ui, sans-serif" font-size="20" fill="#94a3b8">#{reading_time}</text>
        
        <!-- Bottom tagline -->
        <text x="80" y="570" font-family="'Segoe UI', system-ui, sans-serif" font-size="16" fill="#cbd5e1">Deploy AI Agents in Under 1 Minute</text>
      </svg>
    SVG
  end

  def word_wrap(text, max_chars)
    words = text.split(" ")
    lines = []
    current_line = ""
    
    words.each do |word|
      if current_line.empty?
        current_line = word
      elsif (current_line.length + word.length + 1) <= max_chars
        current_line += " " + word
      else
        lines << current_line
        current_line = word
      end
    end
    lines << current_line unless current_line.empty?
    
    # Max 3 lines, truncate last if needed
    result = lines.first(3)
    if lines.length > 3
      result[-1] = result[-1].truncate(max_chars - 3)
    end
    result
  end

  def escape_xml(text)
    text.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;").gsub("'", "&apos;").gsub('"', "&quot;")
  end
end
