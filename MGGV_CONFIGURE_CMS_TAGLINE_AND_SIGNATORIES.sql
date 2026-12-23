-- Store the approved two-line tagline and the authorized signatory settings.
-- Signature image URLs reference the supplied repository assets; do not replace them with fabricated artwork.
update public.site_settings
set settings = coalesce(settings,'{}'::jsonb) || jsonb_build_object(
  'council_name','ALL INDIA COUNCIL FOR EDUCATIONAL, VOCATIONAL AND PARAMEDICAL SCIENCE',
  'tagline', E'Promotion • Development •\nResearch and Medical Education',
  'signatory_1_name','Dr Manish',
  'signatory_1_title','Authorized Signatory',
  'signatory_1_signature_url','https://raw.githubusercontent.com/abuzarkhan07112002-cell/mahatma-gandhi-global-university/main/assets/signatures/dr-manish-jain.svg',
  'signatory_2_name','Dr Amol',
  'signatory_2_title','Authorized Signatory',
  'signatory_2_signature_url','https://raw.githubusercontent.com/abuzarkhan07112002-cell/mahatma-gandhi-global-university/main/assets/signatures/dr-amol-kharale.svg'
)
where id=true;
