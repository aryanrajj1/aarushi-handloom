'use client';

import {useEffect, useState} from 'react';
import Link from 'next/link';
import {useRouter} from 'next/navigation';
import {supabase} from '../../../lib/supabase';

export default function AuthCallback(){
 const router=useRouter();
 const [message,setMessage]=useState('Confirming your email address...');

 useEffect(()=>{
  if(!supabase){
   setMessage('The store connection is unavailable. Please try again later.');
   return;
  }

  let active=true;
  const {data:{subscription}}=supabase.auth.onAuthStateChange((event,session)=>{
   if(active && session && (event==='SIGNED_IN' || event==='INITIAL_SESSION')){
    router.replace('/');
    router.refresh();
   }
  });

  supabase.auth.getSession().then(({data,error})=>{
   if(!active)return;
   if(error){
    setMessage('We could not confirm this email link. Please try creating your account again or sign in.');
   }else if(data.session){
    router.replace('/');
    router.refresh();
   }else{
    setMessage('Email confirmation could not be completed. Please open the latest confirmation email and try again.');
   }
  });

  return ()=>{
   active=false;
   subscription.unsubscribe();
  };
 },[router]);

 return <main className="wrap" style={{maxWidth:460,padding:'70px 0 90px'}}>
  <div className="panel">
   <div className="eyebrow" style={{color:'var(--gold)'}}>AARUSHI HANDLOOM</div>
   <h1 className="serif" style={{fontSize:30,margin:'12px 0'}}>Email confirmation</h1>
   <p className="muted" role="status">{message}</p>
   <Link href="/login" className="btn" style={{display:'inline-block',marginTop:18}}>BACK TO LOGIN</Link>
  </div>
 </main>;
}
