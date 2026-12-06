import { createContext, useCallback, useContext, useEffect, useState } from 'react'
import { isRecoveryLink, supabase } from '../lib/supabase'

const AuthContext = createContext(null)

export function AuthProvider({ children }) {
  const [session, setSession] = useState(null)
  const [profile, setProfile] = useState(null)
  const [loading, setLoading] = useState(true)
  // True after opening a password-reset link: the app asks for a new password before anything else.
  const [recovering, setRecovering] = useState(isRecoveryLink)

  useEffect(() => {
    let active = true

    supabase.auth
      .getSession()
      .then(({ data }) => {
        if (active) setSession(data.session)
      })
      .finally(() => {
        if (active) setLoading(false)
      })

    const { data: listener } = supabase.auth.onAuthStateChange((event, nextSession) => {
      if (event === 'PASSWORD_RECOVERY') setRecovering(true)
      setSession(nextSession)
      setLoading(false)
    })

    return () => {
      active = false
      listener.subscription.unsubscribe()
    }
  }, [])

  const user = session?.user ?? null

  // Load the matching row from `profiles` (created by the signup trigger).
  useEffect(() => {
    if (!user) {
      setProfile(null)
      return
    }
    let active = true
    supabase
      .from('profiles')
      .select('*')
      .eq('id', user.id)
      .maybeSingle()
      .then(({ data, error }) => {
        if (!active) return
        if (error) console.error('Failed to load profile', error)
        setProfile(data ?? null)
      })
    return () => {
      active = false
    }
  }, [user])

  const signOut = useCallback(() => supabase.auth.signOut(), [])

  /** Save changes to your own profile (username / avatar_emoji / avatar_color). */
  const updateProfile = useCallback(
    async (patch) => {
      const { data, error } = await supabase.from('profiles').update(patch).eq('id', user.id).select('*').single()
      if (error) {
        if (error.code === '23505') throw new Error('That username is already taken.')
        throw error
      }
      setProfile(data)
      return data
    },
    [user],
  )

  const username = profile?.username ?? user?.user_metadata?.username ?? user?.email ?? ''

  const finishRecovery = useCallback(() => setRecovering(false), [])

  const value = { session, user, profile, username, loading, recovering, finishRecovery, signOut, updateProfile }

  return (
    <AuthContext.Provider value={value}>
      {loading ? (
        <div className="flex min-h-screen items-center justify-center text-gray-400">
          <div className="h-8 w-8 animate-spin rounded-full border-2 border-gray-700 border-t-indigo-500" />
        </div>
      ) : (
        children
      )}
    </AuthContext.Provider>
  )
}

export function useAuth() {
  const ctx = useContext(AuthContext)
  if (!ctx) throw new Error('useAuth must be used inside <AuthProvider>')
  return ctx
}
