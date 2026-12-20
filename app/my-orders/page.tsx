'use client';
import {useEffect,useState} from 'react';
import Link from 'next/link';
import {supabase} from '../../lib/supabase';

type SavedOrder={id:string;token:string;ref:string;phone:string};
type OrderData={order:any;status_history:{status:string;changed_at:string}[];requests:any[]};
const statusLabel:Record<string,string>={pending:'Order Placed',accepted:'Order Accepted',rejected:'Order Rejected',preparing:'Preparing',out_for_delivery:'Order Shipped',delivered:'Order Received',cancelled:'Order Cancelled'};
const fmt=(v:string)=>new Date(v).toLocaleString('en-IN',{dateStyle:'medium',timeStyle:'short'});
const requestLabel=(v:string)=>({exchange:'Exchange',refund:'Refund / Damage',damage_report:'Damage Report',cancellation:'Cancellation'}[v]||v);

export default function MyOrders(){
 const [saved,setSaved]=useState<SavedOrder[]>([]);
 const [orders,setOrders]=useState<OrderData[]>([]);
 const [loading,setLoading]=useState(true);
 const [error,setError]=useState('');
 const [query,setQuery]=useState('');
 const [filter,setFilter]=useState('all');
 const [requestOrder,setRequestOrder]=useState<SavedOrder|null>(null);
 const [requestType,setRequestType]=useState('exchange');
 const [reason,setReason]=useState('');
 const [files,setFiles]=useState<File[]>([]);const [requestItems,setRequestItems]=useState<any[]>([]);const [selectedRequestItems,setSelectedRequestItems]=useState<number[]>([]);const [itemFiles,setItemFiles]=useState<Record<number,File[]>>({});
 const [busy,setBusy]=useState(false);
 const [notice,setNotice]=useState('');
 useEffect(()=>{let live=true;(async()=>{
  if(!supabase){setError('Store database is not configured.');setLoading(false);return}
  const {data:{session}}=await supabase.auth.getSession();
  if(!session){window.location.replace('/login?next=/my-orders');return}
  const {data,error}=await supabase.rpc('get_my_customer_orders_v1');
  if(error)throw error;
  if(live)setSaved(Array.isArray(data)?data as SavedOrder[]:[]);
 })().catch(e=>{if(live){setError(e.message||'Could not load your account orders.');setLoading(false)}});return()=>{live=false}},[]);
 useEffect(()=>{if(!saved.length){setLoading(false);setOrders([]);return}if(!supabase){setError('Store database is not configured.');setLoading(false);return}
  let live=true;let busyRefresh=false;
  const load=async()=>{if(busyRefresh)return;busyRefresh=true;try{const results=await Promise.all(saved.map(async s=>{const {data,error}=await supabase!.rpc('get_customer_order_v2',{p_order_id:s.id,p_access_token:s.token});if(error)throw error;return data as OrderData|null}));if(live){setOrders(results.filter(Boolean) as OrderData[]);setError('');setLoading(false)}}catch(e:any){if(live){setError(e.message||'Could not load your orders.');setLoading(false)}}finally{busyRefresh=false}};
  load();const timer=window.setInterval(load,30000);const onFocus=()=>{if(document.visibilityState==='visible')load()};window.addEventListener('focus',onFocus);document.addEventListener('visibilitychange',onFocus);
  return()=>{live=false;window.clearInterval(timer);window.removeEventListener('focus',onFocus);document.removeEventListener('visibilitychange',onFocus)};
 },[saved]);
 const visible=orders.filter(x=>{const o=x.order;const q=query.trim().toLowerCase();const matches=!q||o.id.toLowerCase().includes(q)||String(o.customer_name||'').toLowerCase().includes(q);const req=x.requests||[];const group=filter==='all'||(filter==='active'&&!['delivered','cancelled','rejected'].includes(o.status))||(filter==='delivered'&&o.status==='delivered')||(filter==='cancelled'&&(o.status==='cancelled'||o.status==='rejected'))||(filter==='exchange'&&req.some((r:any)=>r.request_type==='exchange'))||(filter==='refund'&&req.some((r:any)=>['refund','damage_report'].includes(r.request_type)));return matches&&group}).sort((a,b)=>new Date(b.order.created_at).getTime()-new Date(a.order.created_at).getTime());
 function startRequest(s:SavedOrder,type:string,items:any[]=[]){setRequestOrder(s);setRequestType(type);setRequestItems(items);setSelectedRequestItems([]);setItemFiles({});setReason('');setFiles([]);setNotice('')}
 async function submitRequest(){
  if(!supabase||!requestOrder)return;
  if(reason.trim().length<3){setNotice('Please enter a reason (at least 3 characters).');return}
  if(requestType!=='cancellation'&&selectedRequestItems.length===0){setNotice('Select at least one product for this request.');return}
  if(requestType!=='cancellation'&&selectedRequestItems.some(index=>!(itemFiles[index]||[]).length)){setNotice('Attach at least one photo for every selected product.');return}
  if(requestType!=='cancellation'&&selectedRequestItems.some(index=>(itemFiles[index]||[]).length>5)){setNotice('You can attach up to 5 photos per product.');return}
  if(requestType!=='cancellation'&&selectedRequestItems.some(index=>(itemFiles[index]||[]).some(f=>f.size>5*1024*1024))){setNotice('Each photo must be 5 MB or smaller.');return}
  setBusy(true);setNotice('');
  try{
   if(requestType==='cancellation'){
    const {error:rpcError}=await supabase.rpc('create_customer_order_request_v2',{p_order_id:requestOrder.id,p_access_token:requestOrder.token,p_request_type:requestType,p_reason:reason.trim(),p_evidence_urls:[]});
    if(rpcError)throw rpcError;
   }else{
    const submittedItems:any[]=[];
    for(const itemIndex of selectedRequestItems){
     const evidence:string[]=[];
     for(const f of itemFiles[itemIndex]||[]){
      const ext=(f.name.split('.').pop()||'jpg').toLowerCase().replace(/[^a-z0-9]/g,'');
      const path=requestOrder.id+'/'+requestOrder.token+'/'+Date.now()+'-'+itemIndex+'-'+Math.random().toString(36).slice(2)+'.'+ext;
      const {error:upError}=await supabase.storage.from('order-evidence').upload(path,f,{upsert:false,contentType:f.type});
      if(upError)throw upError;
      evidence.push(path);
     }
     submittedItems.push({item_index:itemIndex,evidence_urls:evidence});
    }
    const {error:rpcError}=await supabase.rpc('create_customer_order_request_items_v1',{p_order_id:requestOrder.id,p_access_token:requestOrder.token,p_request_type:requestType,p_reason:reason.trim(),p_items:submittedItems});
    if(rpcError)throw rpcError;
   }
   setNotice('Request submitted successfully.');
   setRequestOrder(null);setReason('');setFiles([]);setRequestItems([]);setSelectedRequestItems([]);setItemFiles({});
   const refreshed=await Promise.all(saved.map(async s=>{const {data,error}=await supabase!.rpc('get_customer_order_v2',{p_order_id:s.id,p_access_token:s.token});if(error)throw error;return data as OrderData|null}));
   setOrders(refreshed.filter(Boolean) as OrderData[]);
  }catch(e:any){setNotice(e.message||'Could not submit your request. Please try again.')}
  finally{setBusy(false)}
 }
 if(loading)return <main className="wrap" style={{padding:'70px 0'}}><p className="muted">Loading your orders...</p></main>;
 return <main className="wrap" style={{padding:'42px 0 80px',maxWidth:900}}>
  <Link href="/" className="muted" style={{fontSize:13}}>← Store home</Link>
  <h1 className="serif" style={{fontSize:38}}>My Orders</h1>
  <p className="muted" style={{fontSize:13}}>Your order history and live status updates.</p>
  {error&&<div className="notice">{error}</div>}
  {notice&&<div className="notice" style={{marginBottom:14}}>{notice}</div>}
  {saved.length===0?<div className="panel"><h2 className="serif">No saved orders</h2><p className="muted">Orders placed while signed in to this account will appear here.</p><Link className="btn" href="/#collection">Shop men's wear</Link></div>:<>
   <div className="panel" style={{marginBottom:18,display:'grid',gap:10}}>
    <input className="field" placeholder="Search by Order ID" value={query} onChange={e=>setQuery(e.target.value)}/>
    <div style={{display:'flex',gap:8,flexWrap:'wrap'}}>{[['all','All'],['active','Active'],['delivered','Delivered'],['cancelled','Cancelled'],['exchange','Exchange Requests'],['refund','Refund Requests']].map(([v,l])=><button key={v} className={'chip '+(filter===v?'active':'')} onClick={()=>setFilter(v)}>{l}</button>)}</div>
   </div>
   {visible.length===0?<div className="panel">No orders match this search or filter.</div>:visible.map(x=>{const o=x.order;const timeline=x.status_history||[];const s=saved.find(v=>v.id===o.id);const reqs=x.requests||[];const deliveredAt=o.delivered_at?new Date(o.delivered_at).getTime():0;const withinWindow=deliveredAt>0&&Date.now()<=deliveredAt+5*86400000;return <article className="panel" key={o.id} style={{marginBottom:16}}>
    <div style={{display:'flex',justifyContent:'space-between',gap:12,flexWrap:'wrap'}}><div><b>Order #{o.id.slice(0,8).toUpperCase()}</b><div className="muted" style={{fontSize:12}}>Placed {fmt(o.created_at)}</div></div><b>{o.delivery_charge_set?`₹${Number(o.total).toLocaleString('en-IN')}`:`Subtotal ₹${Number(o.subtotal||0).toLocaleString('en-IN')} + delivery pending`}</b></div>
    <div style={{margin:'15px 0',padding:'10px 12px',background:'var(--soft, #f6f3ed)',borderRadius:4}}><b>{statusLabel[o.status]||o.status}</b><div className="muted" style={{fontSize:12,marginTop:3}}>Payment: Cash on Delivery</div></div>
    <div style={{fontSize:13,lineHeight:1.8}}><b>Items</b><br/>{(o.items||[]).map((i:any,n:number)=><div key={n}>{i.name} · {i.color||'Default'} · {i.size} · Qty {i.quantity} · ₹{i.price}</div>)}<div className="muted" style={{marginTop:8}}>{o.address}, {o.area}</div><div style={{marginTop:8}}>Subtotal: ₹{Number(o.subtotal||0).toLocaleString('en-IN')}<br/>Delivery charge: {o.delivery_charge_set?`₹${Number(o.delivery_charge||0).toLocaleString('en-IN')}`:'To be confirmed by store'}<br/><b>{o.delivery_charge_set?`Total: ₹${Number(o.total||0).toLocaleString('en-IN')}`:`Subtotal: ₹${Number(o.subtotal||0).toLocaleString('en-IN')} (delivery charge pending)`}</b>{o.delivery_time&&<><br/>Expected delivery: {/^\\d{4}-\\d{2}-\\d{2}$/.test(o.delivery_time)?new Date(o.delivery_time+'T00:00:00').toLocaleDateString('en-IN',{day:'numeric',month:'long',year:'numeric'}):o.delivery_time}</>}</div></div>
    <h3 className="serif" style={{fontSize:20,margin:'20px 0 10px'}}>Order timeline</h3>
    <ol style={{listStyle:'none',padding:0,margin:0,display:'grid',gap:10}}>{timeline.map((t,i)=><li key={i} style={{display:'flex',gap:10,alignItems:'flex-start'}}><span style={{width:9,height:9,borderRadius:99,background:'var(--green)',marginTop:5,flex:'0 0 9px'}}/><span style={{fontSize:13}}><b>{statusLabel[t.status]||t.status}</b><br/><span className="muted">{fmt(t.changed_at)}</span></span></li>)}</ol>
    {reqs.length>0&&<><h3 className="serif" style={{fontSize:20,margin:'18px 0 8px'}}>Request history</h3>{reqs.map((r:any)=><div key={r.id} style={{borderTop:'1px solid var(--line)',padding:'10px 0',fontSize:13}}><b>{requestLabel(r.request_type)}</b> · {r.status.replaceAll('_',' ')}{r.item_snapshot&&<div>{r.item_snapshot.name||'Product'} · {r.item_snapshot.color||'Default'} · {r.item_snapshot.size||'—'} · ₹{Number(r.item_snapshot.price||0).toLocaleString('en-IN')}</div>}<div className="muted">{r.reason}</div>{r.admin_reason&&<div>Admin note: {r.admin_reason}</div>}</div>)}</>}
    {o.status==='delivered'&&o.delivered_at&&<p className="muted" style={{fontSize:12,marginTop:12}}>5-day return/exchange window ends: {fmt(new Date(deliveredAt+5*86400000).toISOString())}. Product must be unused and in original condition with tags. Items damaged after delivery are not eligible.</p>}
    <div style={{display:'flex',gap:8,flexWrap:'wrap',marginTop:18}}>
     {String(o.status||'').toLowerCase()==='pending'&&s&&<button className="outline" style={{padding:'10px 14px',borderColor:'var(--gold)',fontWeight:600}} onClick={()=>startRequest(s,'cancellation')}>Cancel order</button>}
     {o.status==='delivered'&&withinWindow&&s&&<><button className="outline" style={{padding:'10px 14px'}} onClick={()=>startRequest(s,'exchange',o.items||[])}>Request exchange</button><button className="outline" style={{padding:'10px 14px'}} onClick={()=>startRequest(s,'damage_report',o.items||[])}>Report damage / refund</button></>}
     <button className="outline" style={{padding:'10px 14px'}} onClick={()=>{const next=JSON.parse(localStorage.getItem('ah-cart')||'[]');for(const i of o.items||[]){const p={id:i.product_id,name:i.name,price:i.price,stock:99};next.push({product:p,size:i.size,qty:i.quantity,color:i.color||undefined,variant_id:i.variant_id||undefined,images:Array.isArray(i.images)?i.images:undefined})}localStorage.setItem('ah-cart',JSON.stringify(next));window.location.href='/checkout'}}>Reorder</button>
    </div>
    {requestOrder?.id===o.id&&<div className="panel" style={{marginTop:16,border:'1px solid var(--line)'}}><h3 className="serif">{requestLabel(requestType)} request</h3>{requestType!=='cancellation'&&<><p className="muted" style={{fontSize:12}}>Select at least one product. Each selected product needs its own evidence photos (up to 5 photos per product).</p><div style={{display:'grid',gap:12,margin:'12px 0'}}>{requestItems.map((item:any,index:number)=><div key={index} style={{border:'1px solid var(--line)',borderRadius:6,padding:12}}><label style={{display:'flex',gap:9,alignItems:'flex-start',fontSize:13}}><input type="checkbox" checked={selectedRequestItems.includes(index)} onChange={e=>setSelectedRequestItems(old=>e.target.checked?[...old,index]:old.filter(x=>x!==index))}/><span><b>{item.name}</b><br/>{item.color||'Default'} · Size {item.size} · Qty {item.quantity} · ₹{Number(item.price||0).toLocaleString('en-IN')}</span></label>{selectedRequestItems.includes(index)&&<div className="formrow" style={{marginTop:10}}><label className="label">Photos for {item.name} *</label><input type="file" accept="image/jpeg,image/png,image/webp" multiple onChange={e=>setItemFiles(old=>({...old,[index]:Array.from(e.target.files||[]).slice(0,5)}))}/><span className="muted" style={{fontSize:11}}>{(itemFiles[index]||[]).length}/5 photos · max 5 MB each</span></div>}</div>)}</div></>}<div className="formrow"><label className="label">Reason *</label><textarea className="field" rows={3} value={reason} onChange={e=>setReason(e.target.value)} placeholder="Describe your request"/></div><div style={{display:'flex',gap:8,flexWrap:'wrap'}}><button className="btn" disabled={busy} onClick={submitRequest}>{busy?'Submitting...':'Submit request'}</button><button className="outline" style={{padding:'10px 14px'}} onClick={()=>setRequestOrder(null)}>Close</button></div>{notice&&<p className="muted" style={{fontSize:12,marginTop:8}}>{notice}</p>}</div>}
   </article>})}
  </>}
 </main>
}
