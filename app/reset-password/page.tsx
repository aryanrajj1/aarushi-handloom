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
    if (!client) return;

    let valid = false;

    const check = async () => {
      const { data: { session } } = await client.auth.getSession();
      valid = !!session;
      setReady(valid);
      if (!valid) {
        setMessage('This password reset link is invalid or expired. Request a new link from the login page.');
      }
    };

    void check();

    const { data: { subscription } } = client.auth.onAuthStateChange((event, session) => {
      if (event === 'PASSWORD_RECOVERY' && session) {
        valid = true;
        setReady(true);
      }
    });

    return () => subscription.unsubscribe();
  }, [client]);

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    if (!client) return;

    if (password.length < 8) {
      setMessage('Password must be at least 8 characters.');
      return;
    }

    if (password !== confirm) {
      setMessage('Passwords do not match.');
      return;
    }

    setBusy(true);
    const { error } = await client.auth.updateUser({ password });
    setBusy(false);

    if (error) {
      setMessage(error.message);
      return;
    }

    setMessage('Password updated successfully. Please log in with your new password.');
    await client.auth.signOut();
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
              <input className="field" type="password" value={password} onChange={e => setPassword(e.target.value)} minLength={8} required />
            </div>
            <div className="formrow">
              <label className="label">Confirm Password</label>
              <input className="field" type="password" value={confirm} onChange={e => setConfirm(e.target.value)} minLength={8} required />
            </div>
            <button className="btn" disabled={busy}>{busy ? 'UPDATING...' : 'RESET PASSWORD'}</button>
          </form>
        ) : (
          <p className="muted">{message || 'Checking your reset link...'}</p>
        )}
        {message && <div className="notice" style={{ marginTop: 14 }}>{message}</div>}
      </div>
    </main>
  );
}
