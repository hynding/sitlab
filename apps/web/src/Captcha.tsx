/**
 * Cloudflare Turnstile on the sign-up form. The CMS checks the token it hands out
 * (src/middlewares/captcha in each CMS). Without VITE_TURNSTILE_SITE_KEY (local development)
 * nothing renders and sign-up sends no token, which a CMS without a captcha secret accepts.
 */
import { useEffect, useRef } from 'react'

type Turnstile = {
  render: (el: HTMLElement, options: Record<string, unknown>) => string
  reset: (id: string) => void
  remove: (id: string) => void
}
declare global {
  interface Window {
    turnstile?: Turnstile
  }
}

const captchaSiteKey = import.meta.env.VITE_TURNSTILE_SITE_KEY ?? ''

let loading: Promise<Turnstile> | null = null
function loadTurnstile(): Promise<Turnstile> {
  loading ??= new Promise((resolve, reject) => {
    const script = document.createElement('script')
    script.src = 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit'
    script.async = true
    script.onload = () => (window.turnstile ? resolve(window.turnstile) : reject(new Error('Turnstile did not load')))
    script.onerror = () => {
      loading = null
      reject(new Error('Turnstile did not load'))
    }
    document.head.appendChild(script)
  })
  return loading
}

/** Calls onToken with a fresh token, or null when it expires or fails. Change `resetKey` to ask for a new one. */
export function Captcha({ onToken, resetKey }: { onToken: (token: string | null) => void; resetKey: number }) {
  const box = useRef<HTMLDivElement>(null)
  const widget = useRef<string | null>(null)
  const callback = useRef(onToken)
  useEffect(() => {
    callback.current = onToken
  }, [onToken])

  useEffect(() => {
    if (!captchaSiteKey || !box.current) return
    let cancelled = false
    loadTurnstile()
      .then((turnstile) => {
        if (cancelled || !box.current) return
        widget.current = turnstile.render(box.current, {
          sitekey: captchaSiteKey,
          callback: (token: string) => callback.current(token),
          'expired-callback': () => callback.current(null),
          'error-callback': () => callback.current(null),
        })
      })
      .catch(() => callback.current(null))
    return () => {
      cancelled = true
      if (widget.current) window.turnstile?.remove(widget.current)
      widget.current = null
    }
  }, [])

  // a token works once: after a refused sign-up, get another
  useEffect(() => {
    if (resetKey && widget.current) {
      callback.current(null)
      window.turnstile?.reset(widget.current)
    }
  }, [resetKey])

  return captchaSiteKey ? <div className="captcha" ref={box} /> : null
}
