class UsersMailerPreview < ActionMailer::Preview
  def email_address_change
    user = User.without_bots.first
    UsersMailer.email_address_change(user, user.email_address, "new@example.com")
  end

  def email_address_change_notice
    user = User.without_bots.first
    UsersMailer.email_address_change_notice(user, user.email_address, "new@example.com")
  end
end
