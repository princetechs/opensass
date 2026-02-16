module ApplicationHelper
  def markdown(text)
    return "" if text.blank?
    
    renderer = Redcarpet::Render::HTML.new(
      hard_wrap: true,
      filter_html: false,
      link_attributes: { target: "_blank", rel: "noopener" }
    )
    
    markdown_processor = Redcarpet::Markdown.new(
      renderer,
      autolink: true,
      tables: true,
      fenced_code_blocks: true,
      strikethrough: true,
      superscript: true,
      underline: true,
      highlight: true
    )
    
    markdown_processor.render(text).html_safe
  end
end
