class Post < ApplicationRecord
  validates :title, presence: true
  validates :slug, presence: true, uniqueness: true
  validates :body, presence: true
  validates :meta_description, length: { maximum: 160 }
  
  before_validation :generate_slug, if: -> { title.present? && slug.blank? }
  before_save :calculate_reading_time
  
  # Scopes
  scope :published, -> { where('published_at IS NOT NULL AND published_at <= ?', Time.current) }
  scope :featured, -> { where(featured: true) }

  def self.ransackable_attributes(auth_object = nil)
    %w[id title slug author_name published_at featured created_at updated_at reading_time_minutes]
  end

  def self.ransackable_associations(auth_object = nil)
    []
  end
  scope :by_published_date, -> { order(published_at: :desc) }
  
  def published?
    published_at.present? && published_at <= Time.current
  end
  
  def draft?
    !published?
  end
  
  def excerpt(limit = 150)
    # Remove markdown and get plain text excerpt
    plain_text = body.gsub(/[#*`_\[\](){}]/, '').strip
    plain_text.truncate(limit)
  end
  
  def to_param
    slug
  end
  
  private
  
  def generate_slug
    base_slug = title.downcase.gsub(/[^a-z0-9\s]/, '').gsub(/\s+/, '-').strip.gsub(/^-+|-+$/, '')
    candidate_slug = base_slug
    counter = 1
    
    while Post.where(slug: candidate_slug).exists?
      candidate_slug = "#{base_slug}-#{counter}"
      counter += 1
    end
    
    self.slug = candidate_slug
  end
  
  def calculate_reading_time
    # Average reading speed is 200 words per minute
    word_count = body.to_s.split.length
    self.reading_time_minutes = (word_count / 200.0).ceil
  end
end