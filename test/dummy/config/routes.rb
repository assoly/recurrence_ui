Rails.application.routes.draw do
  resources :events, only: %i[new create]

  mount RecurrenceUi::Engine => "/recurrence_ui"
end
