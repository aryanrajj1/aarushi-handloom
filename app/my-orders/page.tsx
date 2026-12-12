'use client';
import {useEffect,useState} from 'react';
import Link from 'next/link';
import {supabase} from '../../lib/supabase';

type SavedOrder={id:string;token:string;ref:string;phone:string};
type OrderData={order:any;status_history:{status:string;changed_at:string}[];requests:any[]};
const statusLabel:Record<string,string>={pending:'Order Placed',accepted:'Order Accepted',rejected:'Order Rejected',preparing:'Preparing',out_for_delivery:'Order Shipped',delivered:'Order Received / Delivered',cancelled:'Order Cancelled'};
const fmt=(v:string)=>new Date(v).toLocaleString('en-IN',{dateStyle:'medium',timeStyle:'short'});

export default function MyOrders(){
 const [saved,setSaved]=useState<SavedOrder[]>([]);
 const [orders,setOrders]=useState<OrderData[]>([]);
 const [loading,setLoading]=useState(true);
 const [error,setError]=useState('');
 const [query,setQuery]=useState('');
 const [filter,setFilter]=useState('all');
 useEffect(()=>{try{const v=JSON.parse(localStorage.getItem('ah-orders')||'[]');if(Array.isArray(v))setSaved(v)}catch{}},[]);
 useEffect(()=>{if(!saved.length){setLoading(false);return}if(!supabase){setError('Store database is not configured.');setLoading(false);return}
  let live=true;
  (async()=>{const results=await Promise.all(saved.map(async s=>{const {data,error}=await supabase!.rpc('get_customer_order_v2',{p_order_id:s.id,p_access_token:s.token});if(error)throw error;return data as OrderData|null}));if(!live)return;setOrders(results.filter(Boolean) as OrderData[]);setLoading(false)})().catch(e=>{if(live){setError(e.message||'Could not load your orders.');setLoading(false)}});
  return()=>{live=false};
 },[saved]);
 const visible=orders.filter(x=>{const o=x.order;const q=query.trim().toLowerCase();const matches=!q||o.id.toLowerCase().includes(q)||String(o.customer_name||'').toLowerCase().includes(q);const s=o.status;const group=filter==='all'||(filter==='active'&&!['delivered','cancelled','rejected'].includes(s))||(filter==='delivered'&&s==='delivered')||(filter==='cancelled'&&(s==='cancelled'||s==='rejected'))||(filter==='requests'&&x.requests.length>0);return matches&&group}).sort((a,b)=>new Date(b.order.created_at).getTime()-new Date(a.order.created_at).getTime());
 function forgetOrder(id:string){const next=saved.filter(x=>x.id!==id);setSaved(next);localStorage.setItem('ah-orders',JSON.stringify(next));setOrders(old=>old.filter(x=>x.order.id!==id))}
 if(loading)return <main className="wrap" style={{padding:'70px 0'}}><p className="muted">Loading your orders...</p></main>;
 return <main className="wrap" style={{padding:'42px 0 80px',maxWidth:900}}>
  <Link href="/" className="muted" style={{fontSize:13}}>← Store home</Link>
  <h1 className="serif" style={{fontSize:38}}>My Orders</h1>
  <p className="muted" style={{fontSize:13}}>Your order history and live status updates.</p>
  {error&&<div className="notice">{error}</div>}
  {saved.length===0?<div className="panel"><h2 className="serif">No saved orders</h2><p className="muted">Orders placed from this browser will appear here automatically. Keep this browser data to retain access to your order history.</p><Link className="btn" href="/#collection">Shop men's wear</Link></div>:<>
   <div className="panel" style={{marginBottom:18,display:'grid',gap:10}}>
    <input className="field" placeholder="Search by Order ID" value={query} onChange={e=>setQuery(e.target.value)}/>
    <div style={{display:'flex',gap:8,flexWrap:'wrap'}}>{[['all','All'],['active','Active'],['delivered','Delivered'],['cancelled','Cancelled'],['requests','Requests']].map(([v,l])=><button key={v} className={'chip '+(filter===v?'active':'')} onClick={()=>setFilter(v)}>{l}</button>)}</div>
   </div>
   {visible.length===0?<div className="panel">No orders match this search or filter.</div>:visible.map(x=>{const o=x.order;const timeline=x.status_history||[];return <article className="panel" key={o.id} style={{marginBottom:16}}>
    <div style={{display:'flex',justifyContent:'space-between',gap:12,flexWrap:'wrap'}}><div><b>Order #{o.id.slice(0,8).toUpperCase()}</b><div className="muted" style={{fontSize:12}}>Placed {fmt(o.created_at)}</div></div><b>₹{Number(o.total).toLocaleString('en-IN')}</b></div>
    <div style={{margin:'15px 0',padding:'10px 12px',background:'var(--soft, #f6f3ed)',borderRadius:4}}><b>{statusLabel[o.status]||o.status}</b><div className="muted" style={{fontSize:12,marginTop:3}}>Payment: Cash on Delivery</div></div>
    <div style={{fontSize:13,lineHeight:1.8}}><b>Items</b><br/>{(o.items||[]).map((i:any,n:number)=><div key={n}>{i.name} · {i.color||'Default'} · {i.size} · Qty {i.quantity} · ₹{i.price}</div>)}<div className="muted" style={{marginTop:8}}>{o.address}, {o.area}</div></div>
    <h3 className="serif" style={{fontSize:20,margin:'20px 0 10px'}}>Order timeline</h3>
    <ol style={{listStyle:'none',padding:0,margin:0,display:'grid',gap:10}}>{timeline.map((t,i)=><li key={i} style={{display:'flex',gap:10,alignItems:'flex-start'}}><span style={{width:9,height:9,borderRadius:99,background:'var(--green)',marginTop:5,flex:'0 0 9px'}}/><span style={{fontSize:13}}><b>{statusLabel[t.status]||t.status}</b><br/><span className="muted">{fmt(t.changed_at)}</span></span></li>)}</ol>
    {x.requests?.length>0&&<><h3 className="serif" style={{fontSize:20,margin:'18px 0 8px'}}>Return / Exchange history</h3>{x.requests.map((r:any)=><div key={r.id} style={{borderTop:'1px solid var(--line)',padding:'10px 0',fontSize:13}}><b>{r.request_type.replace('_',' ').toUpperCase()}</b> · {r.status.replaceAll('_',' ')}<div className="muted">{r.reason}</div>{r.admin_reason&&<div>Admin note: {r.admin_reason}</div>}</div>)}</>}
    {o.status==='delivered'&&o.delivered_at&&<p className="muted" style={{fontSize:12}}>Return / exchange request window ends: {fmt(new Date(new Date(o.delivered_at).getTime()+5*86400000).toISOString())}. Requests must be submitted within 5 days of delivery.</p>}
    <div style={{display:'flex',gap:8,flexWrap:'wrap',marginTop:18}}><button className="outline" style={{padding:'10px 14px'}} onClick={()=>{const next=JSON.parse(localStorage.getItem('ah-cart')||'[]');for(const i of o.items||[]){const p={id:i.product_id,name:i.name,price:i.price,stock:99};next.push({product:p,size:i.size,qty:i.quantity,color:i.color||undefined,variant_id:i.variant_id||undefined,images:Array.isArray(i.images)?i.images:undefined})}localStorage.setItem('ah-cart',JSON.stringify(next));window.location.href='/checkout'}}>Reorder</button><button className="outline" style={{padding:'10px 14px'}} onClick={()=>forgetOrder(o.id)}>Hide from this device</button></div>
   </article>})}
  </>}
 </main>
}
