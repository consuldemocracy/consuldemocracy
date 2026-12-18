module Api::Base
  extend ActiveSupport::Concern

  class AuthenticationError < StandardError
    attr_reader :status

    def initialize(message, status: :unauthorized)
      @status = status
      super(message)
    end
  end

  included do
    skip_forgery_protection
    respond_to :json

    skip_before_action :authenticate_user!
    skip_before_action :authenticate_http_basic
    prepend_before_action :prepare_api_request

    rescue_from AuthenticationError do |error|
      render json: { error: error.message }, status: error.status
    end

    rescue_from ActiveRecord::RecordNotFound do
      render json: { error: "Not found." }, status: :not_found
    end
  end

  def current_user
    return @current_user if defined?(@current_user)

    @current_user = api_current_user
  end

  private

    def prepare_api_request
      request.session_options[:skip] = true
      request.format = :json
    end

    def switch_locale(&)
      I18n.with_locale(current_locale, &)
    end

    def detect_spam(...)
    end

    def api_current_user
      client = authenticate_api_client!
      return nil unless client.writable?

      external_user_id = request.headers["X-Client-User"]
      if external_user_id.blank? && !request.get?
        raise AuthenticationError, "The X-Client-User header is required to identify the user."
      end
      return nil if external_user_id.blank?

      user = client.find_or_create_user!(external_user_id)
      if user.erased? || user.hidden?
        raise AuthenticationError.new("This user cannot use the API.", status: :forbidden)
      end

      apply_verification_assertion!(user, client)
      user
    end

    def authenticate_api_client!
      token = Api::Token.find_active_by_token(api_request_token)
      raise AuthenticationError, "Invalid API token." unless token

      token.client
    end

    def api_request_token
      request.headers["Authorization"].to_s.delete_prefix("Bearer ").presence
    end

    def apply_verification_assertion!(user, client)
      return unless client.read_write_verified?
      return unless verified_assertion?
      return if user.verified_at

      user.update!(verified_at: Time.current)
    end

    def verified_assertion?
      request.headers["X-Client-User-Verified"].to_s.casecmp?("true")
    end
end
