'use client';
import {useState} from 'react';
import {useRouter} from 'next/navigation';
import Link from 'next/link';
import {supabase} from '../../lib/supabase';

export default function CustomerLogin(){
 const router=useRouter();
 const [mode,setMode]=useState<'login'|'signup'>('login');
 const [phone,setPhone]=useState('');const [password,setPassword]=useState('');const [name,setName]=useState('');
 const [busy,setBusy]=useState(false);const [message,setMessage]=useState('');
 async function submit(e:React.FormEvent){
  e.preventDefault();setMessage('');
  if(!/^\\d{10}$/.test(phone)){setMessage('Enter a valid 10-digit mobile number.');return}
  if(password.length<8){setMessage('Password must be at least 8 characters.');return}
  if(!supabase){setMessage('Store connection is unavailable. Please try again later.');return}
  setBusy(true);
  try{
   if(mode==='signup'){
    if(!name.trim()){setMessage('Enter your full name.');setBusy(false);return}
    const {data,error}=await supabase.auth.signUp({phone:'+91'+phone,password,options:{data:{full_name:name.trim()}}});
    if(error)throw error;
    if(!data.session){setMessage('Account created, but phone confirmation is enabled in Supabase. To keep this OTP-free, the store administrator must turn off phone confirmations in Auth settings.');setBusy(false);return}
   }else{
    const {error}=await supabase.auth.signInWithPassword({phone:'+91'+phone,password});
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
   <p className="muted" style={{fontSize:13}}>Use your 10-digit mobile number and password. No OTP is used by this website.</p>
   <div style={{display:'flex',gap:8,margin:'20px 0'}}><button type="button" className={mode==='login'?'btn':'outline'} style={{padding:'10px 16px'}} onClick={()=>{setMode('login');setMessage('')}}>Login</button><button type="button" className={mode==='signup'?'btn':'outline'} style={{padding:'10px 16px'}} onClick={()=>{setMode('signup');setMessage('')}}>Create account</button></div>
   <form onSubmit={submit}>
    {mode==='signup'&&<div className="formrow"><label className="label">Full name</label><input className="field" value={name} onChange={e=>setName(e.target.value)} required autoComplete="name"/></div>}
    <div className="formrow"><label className="label">10-digit mobile number</label><div style={{display:'flex',gap:8}}><span className="field" style={{width:62,background:'#f6f4ee'}}>+91</span><input className="field" inputMode="numeric" autoComplete="tel-national" maxLength={10} value={phone} onChange={e=>setPhone(e.target.value.replace(/\\D/g,'').slice(0,10))} placeholder="Mobile number" required/></div></div>
    <div className="formrow"><label className="label">Password</label><input className="field" type="password" value={password} onChange={e=>setPassword(e.target.value)} minLength={8} autoComplete={mode==='login'?'current-password':'new-password'} required/></div>
    {message&&<div className="notice" role="alert" style={{margin:'12px 0'}}>{message}</div>}
    <button className="btn" style={{width:'100%',marginTop:10}} disabled={busy}>{busy?'PLEASE WAIT...':mode==='login'?'LOGIN':'CREATE ACCOUNT'}</button>
   </form>
   <p className="muted" style={{fontSize:11,marginTop:18}}>Your orders are linked to your signed-in account and are not shown to other customers.</p>
  </div>
 </main>
}
