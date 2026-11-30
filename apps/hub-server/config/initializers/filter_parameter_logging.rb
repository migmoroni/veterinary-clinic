Rails.application.config.filter_parameters += [
  :authorization, :token, :secret, :password, :credential
]
