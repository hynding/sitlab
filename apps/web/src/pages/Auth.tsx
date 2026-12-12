import { useState, type FormEvent } from 'react'
import { go } from '../router'
import { CmsError, resendConfirmation, signIn, signUp, type Backend } from '../cms'
import { Captcha } from '../Captcha'

const captchaSiteKey = import.meta.env.VITE_TURNSTILE_SITE_KEY ?? ''
const NOT_CONFIRMED = 'Your account email is not confirmed'

function describe(e: unknown): string {
  if (e instanceof CmsError) {
    if (e.status === 429) return 'Too many attempts. Please wait a minute and try again.'
    // users-permissions answers wrong credentials, taken names and weak input with a readable 400
    if (e.status === 400) return e.message
    if (e.status === 403) return 'Sign-ups are closed right now.'
  }
  return 'Something went wrong. Please try again.'
}

export function Auth({ mode, backend, confirmed = false }: { mode: 'signin' | 'signup'; backend: Backend; confirmed?: boolean }) {
  const [username, setUsername] = useState('')
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [error, setError] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const [captcha, setCaptcha] = useState<string | null>(null)
  const [captchaReset, setCaptchaReset] = useState(0)
  // set once an account waits for its email to be confirmed: the address to resend to
  const [unconfirmed, setUnconfirmed] = useState<string | null>(null)
  const [resent, setResent] = useState(false)
  const signingUp = mode === 'signup'

  async function onSubmit(event: FormEvent) {
    event.preventDefault()
    setBusy(true)
    setError(null)
    try {
      if (signingUp) {
        const session = await signUp(backend, username.trim(), email.trim(), password, captcha)
        if (!session) {
          setUnconfirmed(email.trim())
          return
        }
      } else await signIn(backend, email.trim(), password)
      go('stories')
    } catch (e) {
      if (!signingUp && e instanceof CmsError && e.message === NOT_CONFIRMED) {
        // the sign-in form takes a username too; resending needs the address
        setUnconfirmed(email.includes('@') ? email.trim() : '')
      } else setError(describe(e))
      if (signingUp) setCaptchaReset((n) => n + 1)
    } finally {
      setBusy(false)
    }
  }

  async function onResend() {
    if (!unconfirmed) return
    setResent(false)
    try {
      await resendConfirmation(backend, unconfirmed)
      setResent(true)
    } catch (e) {
      setError(describe(e))
    }
  }

  if (unconfirmed !== null) {
    return (
      <section className="auth">
        <h1>Check your email</h1>
        <p>
          {signingUp ? 'Your account is created. ' : 'Your email address is not confirmed yet. '}
          Open the link we sent{unconfirmed ? ` to ${unconfirmed}` : ''} to confirm it, then sign in.
        </p>
        {error && <p role="alert">{error}</p>}
        {unconfirmed && (
          <p className="muted">
            No email?{' '}
            <button type="button" className="link" onClick={() => void onResend()}>
              Send it again
            </button>
            {resent && ' Sent.'}
          </p>
        )}
      </section>
    )
  }

  return (
    <section className="auth">
      <h1>{signingUp ? 'Create your account' : 'Welcome back'}</h1>
      {confirmed && <p role="status">Your email is confirmed. Sign in to start writing.</p>}
      <form className="stacked" onSubmit={onSubmit}>
        {signingUp && (
          <label>
            Username
            <input autoComplete="username" value={username} onChange={(e) => setUsername(e.target.value)} minLength={3} required />
          </label>
        )}
        <label>
          {signingUp ? 'Email' : 'Email or username'}
          <input
            type={signingUp ? 'email' : 'text'}
            autoComplete={signingUp ? 'email' : 'username'}
            value={email}
            onChange={(e) => setEmail(e.target.value)}
            required
          />
        </label>
        <label>
          Password
          <input
            type="password"
            autoComplete={signingUp ? 'new-password' : 'current-password'}
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            minLength={signingUp ? 8 : undefined}
            required
          />
        </label>
        {signingUp && <Captcha onToken={setCaptcha} resetKey={captchaReset} />}
        {error && <p role="alert">{error}</p>}
        <button type="submit" disabled={busy || (signingUp && captchaSiteKey !== '' && !captcha)}>
          {busy ? 'Please wait…' : signingUp ? 'Sign up' : 'Sign in'}
        </button>
      </form>
      <p className="muted">
        {signingUp ? (
          <>
            Already have an account? <a href="#/signin">Sign in</a>
          </>
        ) : (
          <>
            New to Sitlab? <a href="#/signup">Create an account</a>
          </>
        )}
      </p>
    </section>
  )
}
