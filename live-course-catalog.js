/* MGGV live course catalogue — reads published course records and displays total programme fees. */
(function(){
 const db=window.supabaseClient;
 if(!db){console.error('MGGV course catalogue: Supabase client unavailable');return;}
 const path=location.pathname.split('/').pop()||'';
 const categoryByPage={
  'arts-humanities.html':'Arts & Humanities',
  'commerce-management.html':'Commerce & Management',
  'computer-education.html':'Computer Education',
  'science-technology.html':'Science & Technology',
  'medical-paramedical.html':'Medical & Paramedical',
  'paramedical.html':'Medical & Paramedical',
  'vocational.html':'Vocational Training'
 };
 const category=categoryByPage[path]||'';
 const all= document.body.dataset.mggvCatalog==='all';
 if(!category&&!all)return;
 const main=document.querySelector('main');
 if(!main)return;
 const fmt=n=>new Intl.NumberFormat('en-IN',{style:'currency',currency:'INR',maximumFractionDigits:0}).format(Number(n||0));
 const esc=s=>String(s??'').replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
 const style=document.createElement('style');
 style.textContent='.mggv-live{max-width:1240px;margin:28px auto;padding:0 18px;color:#243447;font-family:Arial,sans-serif}.mggv-live .toolbar{display:grid;grid-template-columns:minmax(220px,2fr) minmax(150px,1fr);gap:10px;margin:18px 0}.mggv-live input,.mggv-live select{width:100%;padding:12px;border:1px solid #cbd5df;border-radius:8px;background:#fff;font:inherit}.mggv-live .summary{padding:12px 15px;background:#eef5fc;border-left:4px solid #0b65a5;border-radius:6px;margin:12px 0}.mggv-live .grid{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:16px}.mggv-live .card{display:flex;flex-direction:column;background:#fff;border:1px solid #dce4ed;border-radius:12px;padding:16px;box-shadow:0 3px 12px #142d450d;min-width:0}.mggv-live .card h3{font-size:17px;line-height:1.45;color:#123b63;margin:0 0 8px}.mggv-live .meta{font-size:13px;color:#526477;margin:4px 0}.mggv-live .fee{margin-top:10px;background:#edf7eb;color:#245a2a;padding:7px 10px;border-radius:7px;font-weight:750;font-size:13px;line-height:1.35}.mggv-live .card-actions{display:flex;justify-content:flex-end;margin-top:9px}.mggv-live .apply-now{display:inline-flex;align-items:center;justify-content:center;padding:9px 15px;border-radius:7px;background:#b87912;color:#fff;text-decoration:none;font-size:13px;font-weight:750}.mggv-live .apply-now:hover,.mggv-live .apply-now:focus{background:#895708;outline:2px solid #e9c36e;outline-offset:2px}.mggv-live .code{font-size:11px;color:#718096;margin-top:8px}.mggv-live .empty{padding:24px;text-align:center;background:#fff;border:1px dashed #b7c5d2;border-radius:10px}@media(max-width:850px){.mggv-live .grid{grid-template-columns:repeat(2,minmax(0,1fr))}}@media(max-width:560px){.mggv-live .grid,.mggv-live .toolbar{grid-template-columns:1fr}}';
 document.head.appendChild(style);
 main.innerHTML='<section class="mggv-live"><h2>'+ (all?'Course & Fee Catalogue':esc(category)+' — Courses & Fees')+'</h2><p>Search courses and view the approved total programme fee. All amounts are displayed in Indian Rupees.</p><div class="toolbar"><input id="mggv-search" type="search" placeholder="Search course name or course code"><select id="mggv-level"><option value="">All programme levels</option></select></div><div class="summary" id="mggv-summary">Loading published courses and fees…</div><div class="grid" id="mggv-grid"></div></section>';
 const search=main.querySelector('#mggv-search'),level=main.querySelector('#mggv-level'),summary=main.querySelector('#mggv-summary'),grid=main.querySelector('#mggv-grid');
 let rows=[];
 function render(){
  const q=search.value.trim().toLowerCase(),lv=level.value;
  const shown=rows.filter(c=>(!lv||c.level===lv)&&(!q||[c.title,c.course_code,c.category].some(v=>String(v||'').toLowerCase().includes(q))));
  summary.textContent=shown.length+' of '+rows.length+' published courses · every listed course has a total fee.';
  grid.replaceChildren();
  if(!shown.length){const p=document.createElement('p');p.className='empty';p.textContent='No courses match your search.';grid.append(p);return;}
  const frag=document.createDocumentFragment();
  shown.forEach(c=>{
   const card=document.createElement('article');card.className='card';
   const h=document.createElement('h3');h.textContent=c.title;card.append(h);
   const cat=document.createElement('div');cat.className='meta';cat.textContent=c.category;card.append(cat);
   const dur=document.createElement('div');dur.className='meta';dur.textContent='Duration: '+(c.duration||'Not specified');card.append(dur);
   const elig=document.createElement('div');elig.className='meta';elig.textContent='Eligibility: '+(c.eligibility||'As per programme rules');card.append(elig);
   const fee=document.createElement('div');fee.className='fee';fee.textContent='Total Programme Fee: '+fmt(c.total_fee);card.append(fee);
   const code=document.createElement('div');code.className='code';code.textContent='Course Code: '+c.course_code;card.append(code);
   const actions=document.createElement('div');actions.className='card-actions';const apply=document.createElement('a');apply.className='apply-now';apply.textContent='Apply Now';apply.href='admission.html?course='+encodeURIComponent(c.course_code);apply.setAttribute('aria-label','Apply now for '+c.title);actions.append(apply);card.append(actions);
   frag.append(card);
  });grid.append(frag);
 }
 search.addEventListener('input',render);level.addEventListener('change',render);
 (async()=>{
  try{
   let query=db.from('courses').select('course_code,title,category,level,duration,eligibility,total_fee').eq('is_published',true).order('category').order('title');
   if(category)query=query.eq('category',category);
   const {data,error}=await query;
   if(error)throw error;
   rows=data||[];
   if(rows.some(c=>c.total_fee===null||Number(c.total_fee)<=0))throw new Error('Fee validation failed: a published course has no positive total fee.');
   [...new Set(rows.map(c=>c.level).filter(Boolean))].sort().forEach(v=>level.add(new Option(v,v)));
   render();
  }catch(e){summary.textContent='Course data could not be loaded: '+e.message;grid.replaceChildren();}
 })();
})();