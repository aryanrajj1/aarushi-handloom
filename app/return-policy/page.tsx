import Link from 'next/link';

export default function ReturnPolicy(){
 return <main className="wrap" style={{maxWidth:820,padding:'48px 0 80px'}}>
  <Link href="/" className="muted" style={{fontSize:13}}>← Store home</Link>
  <div className="eyebrow" style={{color:'var(--gold)',marginTop:24}}>AARUSHI HANDLOOM · MEN'S WEAR</div>
  <h1 className="serif" style={{fontSize:40}}>Open Delivery, Exchange & Refund Policy</h1>
  <p className="muted" style={{lineHeight:1.8}}>Please read this policy before placing your order. These rules apply to orders placed through AARUSHI HANDLOOM.</p>
  <section className="panel" style={{marginTop:20}}>
   <h2 className="serif">Open delivery</h2>
   <ul style={{lineHeight:1.9,paddingLeft:20}}>
    <li>Where the delivery partner permits it, ask to inspect the parcel before accepting it.</li>
    <li>Check the garment and packaging in the presence of the delivery person.</li>
    <li>Take a clear photo or video of the parcel and garment during the inspection, especially if you notice damage.</li>
    <li>If the parcel cannot be opened before acceptance, contact the store immediately and keep the packaging and evidence.</li>
   </ul>
  </section>
  <section className="panel" style={{marginTop:14}}>
   <h2 className="serif">Exchange — within 5 days</h2>
   <ul style={{lineHeight:1.9,paddingLeft:20}}>
    <li>Exchange requests must be submitted within 5 days from the delivery date.</li>
    <li>Product photos are required with the request.</li>
    <li>The garment must be unused, unwashed and in its original condition with tags and packaging.</li>
    <li>Damage, tears or poor condition caused after delivery by the customer will not qualify for exchange.</li>
    <li>Exchange is subject to inspection and approval by the store and availability of the requested item.</li>
   </ul>
  </section>
  <section className="panel" style={{marginTop:14}}>
   <h2 className="serif">Refund — only for damaged or torn items received</h2>
   <ul style={{lineHeight:1.9,paddingLeft:20}}>
    <li>A refund may be approved if the garment is received torn or damaged.</li>
    <li>Report the issue within 5 days of delivery and submit clear photos or video evidence.</li>
    <li>The store will review the evidence and inspect the case before approving or rejecting the refund.</li>
    <li>Damage caused by use, washing, alteration or mishandling after delivery is not eligible for refund.</li>
    <li>Refunds are not offered for change of mind or ordinary size / preference issues; eligible cases are handled through exchange.</li>
   </ul>
  </section>
  <section className="panel" style={{marginTop:14}}>
   <h2 className="serif">How to request</h2>
   <p style={{lineHeight:1.8}}>Open My Orders, select the delivered order and submit the exchange or damage/refund request with the required evidence within 5 days. The store will update the request status on your order page. A replacement is marked as <b>Exchange Received</b> after the customer confirms that the exchanged item has been received.</p>
  </section>
  <p className="muted" style={{fontSize:12,lineHeight:1.7,marginTop:18}}>AARUSHI HANDLOOM may decline a request if the item does not meet the conditions above or the evidence is insufficient. Please contact the store if you need help.</p>
 </main>
}
