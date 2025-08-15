require 'roda'
require 'vips'
require 'net/http'
require 'uri'
require 'base64'
require 'fileutils'
require 'dotenv/load'

class App < Roda
  plugin :json
  plugin :status_handler

  MAX_FILE_SIZE = (ENV['MAX_FILE_SIZE'] || 5242880).to_i
  STORAGE_DIR = ENV['STORAGE_DIR'] || 'storage'
  ALLOWED_TYPES = %w[image/jpeg image/png].freeze

  route do |r|
    r.on 'image' do
      r.get do
        uri = r.params['uri']
        width = r.params['width']&.to_i
        height = r.params['height']&.to_i
        force_refresh = r.params['force_refresh'] == 'true'

        unless uri
          response.status = 400
          { error: 'Missing uri parameter' }
        end

        begin
          cached_file_path = generate_cache_path(uri, width, height)
          
          if !force_refresh && File.exist?(cached_file_path)
            serve_cached_image(cached_file_path)
          else
            download_and_process_image(uri, width, height, cached_file_path)
          end
        rescue => e
          handle_error(e)
        end
      end
    end

    r.root do
      { status: 'Image resizing API is running' }
    end

    response.status = 405
    { error: 'Method not allowed' }
  end

  private

  def generate_cache_path(uri, width, height)
    encoded_uri = Base64.strict_encode64(uri)
    dimensions = if width && height
                   "#{width}x#{height}"
                 elsif width
                   "#{width}xauto"
                 elsif height
                   "autox#{height}"
                 else
                   nil
                 end

    FileUtils.mkdir_p(STORAGE_DIR) unless Dir.exist?(STORAGE_DIR)
    
    filename_parts = [encoded_uri]
    filename_parts << dimensions if dimensions
    filename_parts << 'tmp'
    
    File.join(STORAGE_DIR, filename_parts.join('.'))
  end

  def serve_cached_image(file_path)
    content_type = determine_content_type_from_path(file_path)
    response['Content-Type'] = content_type
    response['Cache-Control'] = 'public, max-age=31536000'
    response['Expires'] = (Time.now + 31536000).httpdate
    
    File.read(file_path)
  end

  def download_and_process_image(uri, width, height, cache_path)
    parsed_uri = URI.parse(uri)
    
    Net::HTTP.start(parsed_uri.host, parsed_uri.port, use_ssl: parsed_uri.scheme == 'https') do |http|
      request = Net::HTTP::Get.new(parsed_uri.request_uri)
      
      http.request(request) do |response|
        unless response.code == '200'
          raise "Failed to download image: HTTP #{response.code}"
        end

        content_length = response['content-length']&.to_i
        if content_length && content_length > MAX_FILE_SIZE
          response.status = 413
          return { error: 'Content too large' }
        end

        content_type = response['content-type']
        unless ALLOWED_TYPES.include?(content_type)
          response.status = 415
          return { error: 'Unsupported media type' }
        end

        image_data = String.new
        size_downloaded = 0

        response.read_body do |chunk|
          size_downloaded += chunk.bytesize
          if size_downloaded > MAX_FILE_SIZE
            response.status = 413
            return { error: 'Content too large' }
          end
          image_data << chunk
        end

        begin
          image = Vips::Image.new_from_buffer(image_data, '')
          
          unless %w[jpeg png].include?(image.get('vips-loader'))
            response.status = 415
            return { error: 'Unsupported media type' }
          end

          processed_image = resize_image(image, width, height)
          
          extension = content_type == 'image/jpeg' ? 'jpg' : 'png'
          final_cache_path = cache_path.gsub('.tmp', ".#{extension}")
          
          save_image(processed_image, final_cache_path, extension)
          
          response['Content-Type'] = content_type
          response['Cache-Control'] = 'public, max-age=31536000'
          response['Expires'] = (Time.now + 31536000).httpdate
          
          File.read(final_cache_path)
        rescue Vips::Error => e
          response.status = 415
          { error: 'Unsupported media type' }
        end
      end
    end
  rescue URI::InvalidURIError
    response.status = 400
    { error: 'Invalid URI' }
  rescue => e
    response.status = 500
    { error: 'Internal server error' }
  end

  def resize_image(image, width, height)
    return image unless width || height

    original_width = image.width
    original_height = image.height

    if width && height
      scale_x = width.to_f / original_width
      scale_y = height.to_f / original_height
      scale = [scale_x, scale_y].min
      
      new_width = (original_width * scale).round
      new_height = (original_height * scale).round
    elsif width
      scale = width.to_f / original_width
      new_width = width
      new_height = (original_height * scale).round
    elsif height
      scale = height.to_f / original_height
      new_width = (original_width * scale).round
      new_height = height
    end

    image.resize(scale)
  end

  def save_image(image, path, extension)
    case extension
    when 'jpg'
      image.write_to_file(path, Q: 85)
    when 'png'
      image.write_to_file(path, compression: 6)
    end
  end

  def determine_content_type_from_path(path)
    case File.extname(path).downcase
    when '.jpg', '.jpeg'
      'image/jpeg'
    when '.png'
      'image/png'
    else
      'application/octet-stream'
    end
  end

  def handle_error(error)
    case error
    when URI::InvalidURIError
      response.status = 400
      { error: 'Invalid URI' }
    else
      response.status = 500
      { error: 'Internal server error' }
    end
  end
end