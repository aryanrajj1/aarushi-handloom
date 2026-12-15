'use client';
import {useState} from 'react';
import {useRouter} from 'next/navigation';
import Link from 'next/link';
import {supabase} from '../../lib/supabase';

export default function CustomerLogin(){
 const router=useRouter();
 const [mode,setMode]=useState<'login'|'signup'>('login');
 const [email,setEmail]=useState('');const [password,setPassword]=useState('');const [name,setName]=useState('');
 const [busy,setBusy]=useState(false);const [message,setMessage]=useState('');
 async function submit(e:React.FormEvent){
  e.preventDefault();setMessage('');
  const normalizedEmail=email.trim().toLowerCase();
  if(!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(normalizedEmail)){setMessage('Enter a valid email address.');return}
  if(password.length<8){setMessage('Password must be at least 8 characters.');return}
  if(!supabase){setMessage('Store connection is unavailable. Please try again later.');return}
  if(mode==='signup'&&!name.trim()){setMessage('Enter your full name.');return}
  setBusy(true);
  try{
   if(mode==='signup'){
    const {data,error}=await supabase.auth.signUp({email:normalizedEmail,password,options:{data:{full_name:name.trim()}}});
    if(error)throw error;
    if(!data.session){setMessage('Account created. Email confirmation is enabled in Supabase; the store administrator must turn it off for password-only signup without email verification.');return}
   }else{
    const {error}=await supabase.auth.signInWithPassword({email:normalizedEmail,password});
    if(error)throw error;
   }
   const nextPath=new URLSearchParams(window.location.search).get('next')||'/';router.replace(nextPath);router.refresh();
  }catch(e:any){setMessage(e.message||'Could not complete sign in.')}
  finally{setBusy(false)}
 }
 return <main className="wrap" style={{maxWidth:460,padding:'70px 0 90px'}}>
  <div className="panel">
   <Link href="/" className="muted" style={{fontSize:13}}>← Aarushi Handloom</Link>
   <div className="eyebrow" style={{color:'var(--gold)',marginTop:22}}>CUSTOMER ACCOUNT</div>
   <h1 className="serif" style={{fontSize:34,margin:'8px 0'}}> {mode==='login'?'Welcome back':'Create your account'}</h1>
   <p className="muted" style={{fontSize:13}}>Use your email address and password to access your account.</p>
   <div style={{display:'flex',gap:8,margin:'20px 0'}}><button type="button" className={mode==='login'?'btn':'outline'} style={{padding:'10px 16px'}} onClick={()=>{setMode('login');setMessage('')}}>Login</button><button type="button" className={mode==='signup'?'btn':'outline'} style={{padding:'10px 16px'}} onClick={()=>{setMode('signup');setMessage('')}}>Create account</button></div>
   <form onSubmit={submit}>
    {mode==='signup'&&<div className="formrow"><label className="label">Full name</label><input className="field" value={name} onChange={e=>setName(e.target.value)} required autoComplete="name"/></div>}
    <div className="formrow"><label className="label">Email address</label><input className="field" type="email" autoComplete="email" value={email} onChange={e=>setEmail(e.target.value)} placeholder="you@example.com" required/></div>
    <div className="formrow"><label className="label">Password</label><input className="field" type="password" value={password} onChange={e=>setPassword(e.target.value)} minLength={8} autoComplete={mode==='login'?'current-password':'new-password'} required/></div>
    {message&&<div className="notice" role="alert" style={{margin:'12px 0'}}>{message}</div>}
    <button className="btn" style={{width:'100%',marginTop:10}} disabled={busy}>{busy?'PLEASE WAIT...':mode==='login'?'LOGIN':'CREATE ACCOUNT'}</button>
   </form>
   <p className="muted" style={{fontSize:11,marginTop:18}}>Your orders are linked to your signed-in account and are not shown to other customers.</p>
  </div>
 </main>
}
