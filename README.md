# Auna

Multi-tenant booking platform (first customer: a padel/tennis club). Each business is an
`Account` on its own subdomain; all data is scoped by `account_id` with `acts_as_tenant`.

- Rails 8.1, PostgreSQL, Hotwire, Tailwind, Solid Queue
- Spanish by default, English as an option (`config/locales/{es,en}.yml`)
- Roles per user: owner, admin, staff, customer. Emails are unique per business.

## Run it

```bash
export PATH=$HOME/.rbenv/versions/3.4.10/bin:$PATH   # Ruby 3.4 (see .ruby-version)
brew services start postgresql@15
bin/rails db:create db:migrate db:seed
bin/rails server
```

Open http://padelclub.localhost:3000 (owner@padelclub.test / password123) or
http://studio.localhost:3000 (owner@studio.test / password123).
`BASE_DOMAIN` (default `localhost`) is the platform domain businesses hang off.

## Google sign-in (optional)

The "Continuar con Google" button appears once credentials exist. Without them the app works
with email + password only.

1. In Google Cloud Console create an **OAuth client ID** of type *Web application*.
2. Add this **Authorized redirect URI** (a single one for every business; businesses live on
   subdomains but Google only ever redirects to the platform host):
   - development: `http://localhost:3000/auth/google/callback`
   - production: `https://<your-domain>/auth/google/callback`
3. Export the credentials before starting the server:

```bash
export GOOGLE_CLIENT_ID=...
export GOOGLE_CLIENT_SECRET=...
export PLATFORM_URL=http://localhost:3000   # the platform host's public URL (https in production)
```

Flow: the business's subdomain starts the login, Google returns to the platform host, which
hands the result back to the subdomain as a short-lived encrypted token bound to the browser
that started it. See `app/models/google_oauth.rb`.

People who sign up with Google are asked for last name, phone and DNI before they can book.

## Test

```bash
bin/rails test
```

`test/models/tenant_isolation_test.rb` and `test/controllers/tenant_routing_test.rb` prove one
business can never see another's data.
