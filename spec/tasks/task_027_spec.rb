# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 027: Account Security" do
  describe "User model" do
    it "includes lockable devise module" do
      expect(User.devise_modules).to include(:lockable)
    end

    it "includes timeoutable devise module" do
      expect(User.devise_modules).to include(:timeoutable)
    end

    it "responds to lockable methods" do
      user = build(:user)
      expect(user).to respond_to(:access_locked?)
      expect(user).to respond_to(:lock_access!)
      expect(user).to respond_to(:unlock_access!)
      expect(user).to respond_to(:failed_attempts)
      expect(user).to respond_to(:unlock_token)
      expect(user).to respond_to(:locked_at)
    end

    it "responds to timeoutable methods" do
      user = build(:user)
      expect(user).to respond_to(:timedout?)
    end
  end

  describe "Devise configuration" do
    it "configures lock_strategy as failed_attempts" do
      expect(Devise.lock_strategy).to eq(:failed_attempts)
    end

    it "configures maximum_attempts to 5" do
      expect(Devise.maximum_attempts).to eq(5)
    end

    it "configures unlock_in to 1 hour" do
      expect(Devise.unlock_in).to eq(1.hour)
    end

    it "configures unlock_strategy as both" do
      expect(Devise.unlock_strategy).to eq(:both)
    end

    it "configures timeout_in to 30 minutes" do
      expect(Devise.timeout_in).to eq(30.minutes)
    end

    it "enables last_attempt_warning" do
      expect(Devise.last_attempt_warning).to be true
    end
  end

  describe "lockable behavior" do
    it "locks account after maximum failed attempts" do
      user = create(:user)

      # Simulate failed attempts
      user.failed_attempts = Devise.maximum_attempts
      user.lock_access!

      expect(user.access_locked?).to be true
      expect(user.locked_at).to be_present
    end

    it "generates unlock token when locked" do
      user = create(:user)
      user.lock_access!

      expect(user.unlock_token).to be_present
    end

    it "can unlock access" do
      user = create(:user)
      user.lock_access!
      user.unlock_access!

      expect(user.access_locked?).to be false
      expect(user.failed_attempts).to eq(0)
    end
  end
end
