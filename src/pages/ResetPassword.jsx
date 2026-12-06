import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { KeyRound } from 'lucide-react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../context/AuthContext'

/** Shown after opening the password-reset email link: pick a new password. */
export default function ResetPassword() {
  const navigate = useNavigate()
  const { session, finishRecovery, signOut } = useAuth()
  const [password, setPassword] = useState('')
  const [confirm, setConfirm] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')

  async function handleSubmit(e) {
    e.preventDefault()
    setError('')
    if (password !== confirm) {
      setError('Passwords don’t match.')
      return
    }
    setBusy(true)
    const { error: err } = await supabase.auth.updateUser({ password })
    setBusy(false)
    if (err) {
      setError(err.message)
      return
    }
    finishRecovery()
    navigate('/', { replace: true })
  }

  async function backToLogin() {
    if (session) await signOut()
    finishRecovery()
    navigate('/login', { replace: true })
  }

  return (
    <div className="flex min-h-screen items-center justify-center px-4 pb-10 pt-[calc(2.5rem+env(safe-area-inset-top))]">
      <div className="mx-auto w-full max-w-sm">
        <div className="mb-8 flex flex-col items-center gap-2 text-center">
          <img src={`${import.meta.env.BASE_URL}logo.png`} alt="" className="h-12 w-12 rounded-full shadow-glow" />
          <h1 className="font-display text-3xl font-bold tracking-tight">Set a new password</h1>
        </div>

        {!session ? (
          <div className="card space-y-4 p-6 text-center">
            <p className="text-sm text-rose-400">This reset link is invalid or has expired. Request a new one from the login page.</p>
            <button type="button" className="btn-primary w-full py-2.5" onClick={backToLogin}>
              Back to login
            </button>
          </div>
        ) : (
          <form onSubmit={handleSubmit} className="card space-y-4 p-6">
            <p className="text-sm text-gray-400">
              Signed in as <span className="text-gray-200">{session.user.email}</span>
            </p>
            <label className="block space-y-1.5">
              <span className="text-xs font-medium text-gray-400">New password</span>
              <input
                className="input"
                type="password"
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                placeholder="••••••••"
                autoComplete="new-password"
                minLength={6}
                required
                autoFocus
              />
            </label>
            <label className="block space-y-1.5">
              <span className="text-xs font-medium text-gray-400">Confirm password</span>
              <input
                className="input"
                type="password"
                value={confirm}
                onChange={(e) => setConfirm(e.target.value)}
                placeholder="••••••••"
                autoComplete="new-password"
                minLength={6}
                required
              />
            </label>

            {error && <p className="text-sm text-rose-400">{error}</p>}

            <button type="submit" className="btn-primary w-full py-2.5" disabled={busy}>
              <KeyRound className="h-4 w-4" />
              {busy ? 'Saving…' : 'Save password'}
            </button>
            <button type="button" className="w-full text-xs text-gray-500 hover:text-gray-300" onClick={backToLogin}>
              Cancel
            </button>
          </form>
        )}
      </div>
    </div>
  )
}
