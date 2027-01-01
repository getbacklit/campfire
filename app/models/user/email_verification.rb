module User::EmailVerification
  extend ActiveSupport::Concern

  included do
    validates :email_address, format: { with: URI::MailTo::EMAIL_REGEXP }, on: :email_address_verification
  end

  attr_reader :unverified_email_address

  # A new address is checked like any other, current password and all, but only the link emailed to it makes the
  # change, so nobody can move an account to an address they don't own.
  def update_verifying_email_address(attributes)
    assign_attributes attributes

    if will_save_change_to_email_address? && email_address.present?
      update_and_verify_email_address
    else
      save
    end
  end

  private
    def update_and_verify_email_address
      new_email_address = email_address

      if valid?(:email_address_verification)
        restore_email_address!
        save!

        UsersMailer.email_address_change(self, email_address, new_email_address).deliver_later
        UsersMailer.email_address_change_notice(self, email_address, new_email_address).deliver_later
        @unverified_email_address = new_email_address
      end
    end
end
