# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 002: User Authentication", type: :task do
  describe "User model" do
    it "exists" do
      expect(defined?(User)).to eq("constant")
    end

    it "has Devise modules" do
      expect(User.devise_modules).to include(:database_authenticatable)
      expect(User.devise_modules).to include(:registerable)
      expect(User.devise_modules).to include(:recoverable)
      expect(User.devise_modules).to include(:rememberable)
      expect(User.devise_modules).to include(:validatable)
    end
  end

  describe "User validations" do
    it "validates presence of first_name" do
      user = build(:user, first_name: nil)
      expect(user).not_to be_valid
      expect(user.errors[:first_name]).to include("can't be blank")
    end

    it "validates presence of last_name" do
      user = build(:user, last_name: nil)
      expect(user).not_to be_valid
      expect(user.errors[:last_name]).to include("can't be blank")
    end

    it "validates presence of email" do
      user = build(:user, email: nil)
      expect(user).not_to be_valid
    end

    it "validates length of first_name" do
      user = build(:user, first_name: "a" * 51)
      expect(user).not_to be_valid
    end

    it "validates length of last_name" do
      user = build(:user, last_name: "a" * 51)
      expect(user).not_to be_valid
    end
  end

  describe "User factory" do
    it "creates a valid user" do
      user = build(:user)
      expect(user).to be_valid
    end

    it "creates a confirmed user by default" do
      user = create(:user)
      expect(user.confirmed?).to be true
    end

    it "can create an unconfirmed user" do
      user = create(:user, :unconfirmed)
      expect(user.confirmed?).to be false
    end

    it "can create an admin user" do
      user = create(:user, :admin)
      expect(user.admin?).to be true
    end
  end

  describe "User instance methods" do
    let(:user) { build(:user, first_name: "John", last_name: "Doe") }

    it "returns full_name" do
      expect(user.full_name).to eq("John Doe")
    end

    it "returns admin? correctly for non-admin" do
      expect(user.admin?).to be false
    end

    it "returns admin? correctly for admin" do
      user.admin = true
      expect(user.admin?).to be true
    end
  end

  describe "User authentication" do
    let!(:user) { create(:user, email: "test@example.com", password: "password123") }

    it "authenticates with correct password" do
      authenticated = User.find_by(email: "test@example.com")&.valid_password?("password123")
      expect(authenticated).to be true
    end

    it "rejects incorrect password" do
      authenticated = User.find_by(email: "test@example.com")&.valid_password?("wrongpassword")
      expect(authenticated).to be false
    end
  end

  describe "User database columns" do
    it "has email column" do
      expect(User.column_names).to include("email")
    end

    it "has encrypted_password column" do
      expect(User.column_names).to include("encrypted_password")
    end

    it "has first_name column" do
      expect(User.column_names).to include("first_name")
    end

    it "has last_name column" do
      expect(User.column_names).to include("last_name")
    end

    it "has admin column" do
      expect(User.column_names).to include("admin")
    end

    it "has confirmed_at column" do
      expect(User.column_names).to include("confirmed_at")
    end
  end
end
