'use client';

import { useEffect, useState } from 'react';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { supabase } from '../../lib/supabase';

export default function ResetPassword() {
  const router = useRouter();
  const client = supabase;
  const [password, setPassword] = useState('');
  const [confirm, setConfirm] = useState('');
  const [ready, setReady] = useState(false);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');

  useEffect(() => {
    if (!client) {
      setMessage('Store connection is unavailable. Please try again later.');
      return;
    }

    let active = true;
    let recoveryEventSeen = false;

    // Subscribe before checking the session so a PASSWORD_RECOVERY event
    // cannot be missed while Supabase processes the callback URL.
    const { data: { subscription } } = client.auth.onAuthStateChange((event, session) => {
      if (!active) return;

      if (event === 'PASSWORD_RECOVERY' && session) {
        recoveryEventSeen = true;
        setReady(true);
        setMessage('');
      }
    });

    const checkRecoverySession = async () => {
      const { data: { session }, error } = await client.auth.getSession();
      if (!active || recoveryEventSeen) return;

      if (error) {
        setMessage('This password reset link is invalid or expired. Request a new link from the login page.');
        return;
      }

      const url = new URL(window.location.href);
      const isRecoveryCallback =
        url.searchParams.has('code') ||
        url.searchParams.get('type') === 'recovery' ||
        new URLSearchParams(url.hash.replace(/^#/, '')).get('type') === 'recovery';

      if (session && isRecoveryCallback) {
        setReady(true);
        setMessage('');
      } else {
        setReady(false);
        setMessage('This password reset link is invalid or expired. Request a new link from the login page.');
      }
    };

    void checkRecoverySession();

    return () => {
      active = false;
      subscription.unsubscribe();
    };
  }, [client]);

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    if (!client || !ready || busy) return;

    if (password.length < 8) {
      setMessage('Password must be at least 8 characters.');
      return;
    }

    if (password !== confirm) {
      setMessage('Passwords do not match.');
      return;
    }

    setBusy(true);
    setMessage('');

    const { error } = await client.auth.updateUser({ password });
    if (error) {
      setBusy(false);
      setMessage(error.message || 'Could not update your password. Please request a new reset link.');
      return;
    }

    await client.auth.signOut();
    setBusy(false);
    setMessage('Password updated successfully. Redirecting you to login...');
    window.setTimeout(() => router.replace('/login'), 1200);
  }

  return (
    <main className="wrap" style={{ maxWidth: 460, padding: '70px 0' }}>
      <div className="panel">
        <Link href="/login" className="muted">← Back to login</Link>
        <h1 className="serif">Create a new password</h1>
        <p className="muted" style={{ fontSize: 13 }}>Use at least 8 characters.</p>
        {ready ? (
          <form onSubmit={submit}>
            <div className="formrow">
              <label className="label">New Password</label>
              <input className="field" type="password" value={password} onChange={e => setPassword(e.target.value)} minLength={8} autoComplete="new-password" required />
            </div>
            <div className="formrow">
              <label className="label">Confirm Password</label>
              <input className="field" type="password" value={confirm} onChange={e => setConfirm(e.target.value)} minLength={8} autoComplete="new-password" required />
            </div>
            {message && <div className="notice" role="status" style={{ marginTop: 14 }}>{message}</div>}
            <button className="btn" disabled={busy}>{busy ? 'UPDATING...' : 'RESET PASSWORD'}</button>
          </form>
        ) : (
          <p className="muted" role="status">{message || 'Checking your reset link...'}</p>
        )}
      </div>
    </main>
  );
}
