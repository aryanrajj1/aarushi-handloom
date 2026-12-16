'use client';
import {useEffect,useState} from 'react';
import {useRouter} from 'next/navigation';
import Link from 'next/link';
import {Eye,EyeOff} from 'lucide-react';
import {supabase} from '../../lib/supabase';

function getEmailInboxUrl(value:string){
 const email=value.trim().toLowerCase();
 const domain=email.split('@')[1]||'';
 const encoded=encodeURIComponent(email);
 if(domain==='gmail.com'||domain==='googlemail.com')return `https://mail.google.com/mail/u/0/?authuser=${encoded}`;
 if(['outlook.com','hotmail.com','live.com','msn.com'].includes(domain))return `https://outlook.live.com/mail/0/inbox?login_hint=${encoded}`;
 if(domain==='yahoo.com'||domain==='ymail.com'||domain==='rocketmail.com')return 'https://mail.yahoo.com/';
 if(domain==='icloud.com'||domain==='me.com'||domain==='mac.com')return 'https://www.icloud.com/mail/';
 if(domain==='proton.me'||domain==='protonmail.com')return 'https://mail.proton.me/';
 if(domain==='zoho.com'||domain==='zohomail.com')return 'https://mail.zoho.com/';
 if(domain==='aol.com')return 'https://mail.aol.com/';
 if(domain==='rediffmail.com')return 'https://mail.rediff.com/cgi-bin/login.cgi';
 return `mailto:${encoded}`;
}

export default function CustomerLogin(){
 const router=useRouter();
 const [mode,setMode]=useState<'login'|'signup'>('signup');
 const [email,setEmail]=useState('');const [password,setPassword]=useState('');const [name,setName]=useState('');
 useEffect(()=>{let live=true;if(!supabase)return;supabase.auth.getSession().then(({data,error})=>{if(!live||error||!data.session)return;const requestedPath=new URLSearchParams(window.location.search).get('next')||'/';const nextPath=requestedPath.startsWith('/')&&!requestedPath.startsWith('//')?requestedPath:'/';router.replace(nextPath);router.refresh()});return()=>{live=false}},[router]);
 const [busy,setBusy]=useState(false);const [message,setMessage]=useState('');const [showPassword,setShowPassword]=useState(false);const [needsConfirmation,setNeedsConfirmation]=useState(false);const [resending,setResending]=useState(false);
 async function submit(e:React.FormEvent){
  e.preventDefault();setMessage('');setNeedsConfirmation(false);
  if(!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email.trim())){setMessage('Enter a valid email address.');return}
  if(password.length<8){setMessage('Password must be at least 8 characters.');return}
  if(!supabase){setMessage('Store connection is unavailable. Please try again later.');return}
  setBusy(true);
  try{
   if(mode==='signup'){
    if(!name.trim()){setMessage('Enter your full name.');setBusy(false);return}
    const {data,error}=await supabase.auth.signUp({email:email.trim().toLowerCase(),password,options:{data:{full_name:name.trim()},emailRedirectTo:window.location.origin}});
    if(error)throw error;
    if(!data.session){setMessage('Account created! Open the confirmation email sent by Supabase and click “Confirm email”. You will return to the Aarushi Handloom website automatically.');setBusy(false);return}
   }else{
    const {error}=await supabase.auth.signInWithPassword({email:email.trim().toLowerCase(),password});
    if(error)throw error;
   }
   const requestedPath=new URLSearchParams(window.location.search).get('next')||'/';const nextPath=requestedPath.startsWith('/')&&!requestedPath.startsWith('//')?requestedPath:'/';router.replace(nextPath);router.refresh();
  }catch(e:any){const code=String(e?.code||'').toLowerCase();const detail=String(e?.message||'');if(mode==='login'&&(code==='email_not_confirmed'||detail.toLowerCase().includes('email not confirmed'))){setNeedsConfirmation(true);setMessage(document.documentElement.lang.toLowerCase().startsWith('hi')?'आपका ईमेल अभी सत्यापित नहीं हुआ है। कृपया अपना ईमेल इनबॉक्स खोलें, Supabase की ओर से आया पुष्टि ईमेल खोलें और “Confirm email” पर क्लिक करें। पुष्टि के बाद Aarushi Handloom वेबसाइट खुल जाएगी।':'Your email is not confirmed yet. Please open your email inbox, open the confirmation email sent by Supabase, and click “Confirm email”. After confirmation, the Aarushi Handloom website will open.')}else{setMessage(detail||'Could not complete sign in.')}}
  finally{setBusy(false)}
 }
 async function resendConfirmation(){
  if(!supabase||!email.trim()){setMessage(document.documentElement.lang.toLowerCase().startsWith('hi')?'कृपया पहले अपना ईमेल पता दर्ज करें।':'Please enter your email address first.');return}
  setResending(true);
  try{
   const {error}=await supabase.auth.resend({type:'signup',email:email.trim().toLowerCase(),options:{emailRedirectTo:window.location.origin}});
   if(error)throw error;
   setMessage(document.documentElement.lang.toLowerCase().startsWith('hi')?'पुष्टि ईमेल दोबारा भेज दिया गया है। अपना इनबॉक्स देखें।':'Confirmation email sent again. Please check your inbox.');
   setNeedsConfirmation(false);
  }catch(e:any){setMessage(e.message||'Could not resend the confirmation email.')}
  finally{setResending(false)}
 }
 return <main className="wrap" style={{maxWidth:460,padding:'70px 0 90px'}}>
  <div className="panel">
   <Link href="/" className="muted" style={{fontSize:13}}>← Aarushi Handloom</Link>
   <div className="eyebrow" style={{color:'var(--gold)',marginTop:22}}>CUSTOMER ACCOUNT</div>
   <h1 className="serif" style={{fontSize:34,margin:'8px 0'}}> {mode==='login'?'Welcome back':'Create your account'}</h1>
   <p className="muted" style={{fontSize:13}}>Sign in with your email address and password. Mobile-number login is not used.</p>
   <div style={{display:'flex',gap:8,margin:'20px 0'}}><button type="button" className={mode==='login'?'btn':'outline'} style={{padding:'10px 16px'}} onClick={()=>{setMode('login');setMessage('')}}>Login</button><button type="button" className={mode==='signup'?'btn':'outline'} style={{padding:'10px 16px'}} onClick={()=>{setMode('signup');setMessage('')}}>Create account</button></div>
   <form onSubmit={submit}>
    {mode==='signup'&&<div className="formrow"><label className="label">Full name</label><input className="field" value={name} onChange={e=>setName(e.target.value)} required autoComplete="name"/></div>}
    <div className="formrow"><label className="label">Email address</label><input className="field" type="email" autoComplete="email" value={email} onChange={e=>setEmail(e.target.value)} placeholder="you@example.com" required/>{/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email.trim())&&<a href={getEmailInboxUrl(email)} target="_blank" rel="noopener noreferrer" className="muted" style={{display:'inline-block',fontSize:12,marginTop:7,textDecoration:'underline'}}>{['gmail.com','googlemail.com','outlook.com','hotmail.com','live.com','msn.com','yahoo.com','ymail.com','rocketmail.com','icloud.com','me.com','mac.com','proton.me','protonmail.com','zoho.com','zohomail.com','aol.com','rediffmail.com'].includes(email.trim().toLowerCase().split('@')[1])?'Open your email inbox':'Open your email app'}</a>}</div>
    <div className="formrow"><label className="label">Password</label><div style={{position:'relative'}}><input className="field" style={{paddingRight:mode==='signup'?76:12}} type={mode==='signup'&&showPassword?'text':'password'} value={password} onChange={e=>setPassword(e.target.value)} minLength={8} autoComplete={mode==='login'?'current-password':'new-password'} required/>{mode==='signup'&&<button type="button" className="muted" onClick={()=>setShowPassword(v=>!v)} aria-label={showPassword?'Hide password':'Show password'} style={{position:'absolute',right:12,top:'50%',transform:'translateY(-50%)',background:'transparent',border:0,cursor:'pointer',fontSize:12,fontWeight:600}}>{showPassword?<EyeOff size={18}/>:<Eye size={18} />}</button>}</div></div>
    {message&&<div className="notice" role="alert" style={{margin:'12px 0'}}>{message}</div>}{needsConfirmation&&<button type="button" className="outline" style={{width:'100%',margin:'0 0 12px'}} onClick={resendConfirmation} disabled={resending}>{resending?'PLEASE WAIT...':document.documentElement.lang.toLowerCase().startsWith('hi')?'पुष्टि ईमेल दोबारा भेजें':'Resend confirmation email'}</button>}
    <button className="btn" style={{width:'100%',marginTop:10}} disabled={busy}>{busy?'PLEASE WAIT...':mode==='login'?'LOGIN':'CREATE ACCOUNT'}</button>
   </form>
   <p className="muted" style={{fontSize:11,marginTop:18}}>Your orders are linked to your signed-in account and are not shown to other customers.</p>
  </div>
 </main>
}
