import { createClient } from '@supabase/supabase-js'

const supabaseUrl = import.meta.env.VITE_SUPABASE_URL
const supabaseAnonKey = import.meta.env.VITE_SUPABASE_ANON_KEY

// Read before createClient: supabase-js strips the auth fragment from the URL once it has parsed it.
// A password-reset email link lands here with `#access_token=…&type=recovery`.
export const isRecoveryLink = typeof window !== 'undefined' && /(^|[#&])type=recovery(&|$)/.test(window.location.hash)

// An expired or already-used email link lands with `#error=…&error_description=…` instead.
export const authLinkError = (() => {
  if (typeof window === 'undefined') return ''
  const m = window.location.hash.match(/(?:^#|&)error_description=([^&]*)/)
  return m ? decodeURIComponent(m[1].replace(/\+/g, ' ')) : ''
})()

export const isSupabaseConfigured = Boolean(supabaseUrl && supabaseAnonKey)

if (!isSupabaseConfigured) {
  console.warn(
    '[DashMaxx] VITE_SUPABASE_URL / VITE_SUPABASE_ANON_KEY are missing. Fill in .env.local and restart the dev server.',
  )
}

// Fall back to a placeholder so the app can still render a helpful message instead of crashing.
export const supabase = createClient(
  supabaseUrl || 'http://localhost.invalid',
  supabaseAnonKey || 'missing-anon-key',
)
