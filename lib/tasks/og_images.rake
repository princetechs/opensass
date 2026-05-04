namespace :og do
  desc "Pre-generate PNG OG images for all blog posts using headless Chrome"
  task generate: :environment do
    require "fileutils"
    
    output_dir = Rails.root.join("public", "og")
    FileUtils.mkdir_p(output_dir)
    
    posts = Post.published
    puts "Generating OG images for #{posts.count} posts..."
    
    posts.find_each do |post|
      png_path = output_dir.join("#{post.slug}.png")
      
      if File.exist?(png_path)
        puts "  SKIP #{post.slug} (exists)"
        next
      end
      
      # Build the SVG inline and save it
      svg_path = output_dir.join("#{post.slug}.svg")
      
      # Use the controller's SVG renderer
      controller = OgImagesController.new
      svg = controller.send(:render_og_svg, post)
      File.write(svg_path, svg)
      
      # Convert SVG to PNG using Chrome/Chromium headless
      html_path = output_dir.join("#{post.slug}.html")
      File.write(html_path, <<~HTML)
        <!DOCTYPE html>
        <html>
        <head><style>body{margin:0;padding:0;width:1200px;height:630px;overflow:hidden;}</style></head>
        <body>#{svg}</body>
        </html>
      HTML
      
      # Try chromium/chrome screenshot
      chrome = find_chrome
      if chrome
        system("#{chrome} --headless --no-sandbox --disable-gpu --screenshot=#{png_path} --window-size=1200,630 file://#{html_path} 2>/dev/null")
        if File.exist?(png_path) && File.size(png_path) > 0
          puts "  OK   #{post.slug} (#{File.size(png_path)} bytes)"
        else
          puts "  FAIL #{post.slug} (chrome screenshot failed, keeping SVG)"
        end
      else
        puts "  SVG  #{post.slug} (no chrome found, SVG only)"
      end
      
      # Cleanup temp files
      File.delete(html_path) if File.exist?(html_path)
    end
    
    puts "Done! Images at #{output_dir}"
  end
  
  def find_chrome
    candidates = [
      ENV["CHROME_PATH"],
      "/home/ec2-user/.cache/ms-playwright/chromium-1208/chrome-linux64/chrome",
      `which chromium-browser 2>/dev/null`.strip,
      `which chromium 2>/dev/null`.strip,
      `which google-chrome 2>/dev/null`.strip,
    ].compact.reject(&:empty?)
    
    candidates.find { |c| File.executable?(c) }
  end
end
