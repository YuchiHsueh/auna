Rails.application.routes.draw do
  resource :session
  resource :registration, only: %i[ new create ]
  resource :profile, only: %i[ edit update ]

  # Email confirmation: resend a link (signed in), and open/confirm the emailed one.
  post "email_verification", to: "email_verifications#create", as: :email_verification
  get "email_verification/:token", to: "email_verifications#show", as: :email_verification_confirmation
  patch "email_verification/:token", to: "email_verifications#update"

  # Google sign-in: start and finish on the business's subdomain, callback on the platform host.
  get "auth/google", to: "google_auth#start", as: :google_auth
  get "auth/google/finish", to: "google_auth#finish", as: :google_auth_finish
  get "auth/google/callback", to: "google_callbacks#show", as: :google_auth_callback
  resources :passwords, param: :token
  get "locale/:locale", to: "locales#update", as: :locale, constraints: { locale: /[a-z]{2}/ }

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  # What players see
  resources :events, only: %i[ index show ] do
    resource :reservation, only: %i[ create destroy ]
  end
  resources :reservations, only: :index

  namespace :admin do
    resource :dashboard, only: :show
    resource :settings, only: %i[ show update ]
    resources :units, except: %i[ show destroy ]
    resources :events do
      member do
        post :publish
        post :cancel
      end
    end
    resources :registrations, only: :index do
      member do
        post :approve
        post :reject
        post :cancel
      end
    end
  end

  root "home#show"
end
