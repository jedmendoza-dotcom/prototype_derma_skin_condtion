-- DermaScreen migration 07: complete clinical guidance, medical references,
-- and active ensemble model registration.
-- Safe to run multiple times (idempotent). Run as db_admin or postgres.

BEGIN;

SET LOCAL search_path TO skin_classification_schema, public;

-- 1. Register the trained 3-backbone ensemble model if not already present.
INSERT INTO model_versions (name, version, training_data, accuracy, is_active, trained_at)
VALUES (
    'EffNetB0+V2B0+DenseNet121',
    '4.0',
    'SCIN + DermNet + Fitzpatrick17k (7 classes, 2x TTA)',
    0.5978,
    FALSE,
    CURRENT_DATE
)
ON CONFLICT (name, version) DO UPDATE
SET training_data = EXCLUDED.training_data,
    accuracy      = COALESCE(model_versions.accuracy, EXCLUDED.accuracy);

-- Ensure at least one model is active; prefer v4.0 if nothing else is active.
UPDATE model_versions
SET is_active = TRUE
WHERE name = 'EffNetB0+V2B0+DenseNet121' AND version = '4.0'
  AND NOT EXISTS (SELECT 1 FROM model_versions WHERE is_active);

-- 2. Populate DermNet NZ reference URLs for the extra trained classes & common conditions.
UPDATE skin_conditions SET reference_source = 'DermNet NZ',
  reference_url = CASE code
    WHEN 'folliculitis'          THEN 'https://dermnetnz.org/topics/folliculitis'
    WHEN 'psoriasis'             THEN 'https://dermnetnz.org/topics/psoriasis'
    WHEN 'urticaria'             THEN 'https://dermnetnz.org/topics/urticaria-an-overview'
    WHEN 'contact_dermatitis'    THEN 'https://dermnetnz.org/topics/contact-dermatitis'
    WHEN 'seborrheic_dermatitis' THEN 'https://dermnetnz.org/topics/seborrhoeic-dermatitis'
    WHEN 'tinea_pedis'           THEN 'https://dermnetnz.org/topics/tinea-pedis'
    WHEN 'tinea_versicolor'      THEN 'https://dermnetnz.org/topics/pityriasis-versicolor'
    WHEN 'herpes_zoster'         THEN 'https://dermnetnz.org/topics/herpes-zoster'
    WHEN 'vitiligo'              THEN 'https://dermnetnz.org/topics/vitiligo'
    WHEN 'rosacea'               THEN 'https://dermnetnz.org/topics/rosacea'
    ELSE reference_url
  END
WHERE reference_url IS NULL
  AND code IN (
    'folliculitis', 'psoriasis', 'urticaria', 'contact_dermatitis',
    'seborrheic_dermatitis', 'tinea_pedis', 'tinea_versicolor',
    'herpes_zoster', 'vitiligo', 'rosacea'
  );

-- 3. Seed condition-specific mild and moderate guidance for key ML & portal conditions.
WITH specs(code, severity, urgency, title, advice, see_doctor_when) AS (
  VALUES
  ('acne', 'mild', 'self_care', 'Gentle acne care',
   'Wash gently twice daily with a mild cleanser, use non-comedogenic moisturizer and sunscreen, and avoid squeezing or picking pimples.',
   'See a doctor if breakouts leave dark scars, become painful deep nodules, or do not improve after 6-8 weeks.'),
  ('acne', 'moderate', 'see_doctor_soon', 'Persistent or inflamed acne care',
   'Avoid harsh scrubs and heavy oils. A physician or dermatologist can prescribe targeted topical or oral treatment to prevent scarring.',
   'Consult a doctor soon if there are deep painful cysts, widespread inflammation, or scarring.'),

  ('eczema', 'mild', 'self_care', 'Soothing dry, itchy skin',
   'Apply fragrance-free moisturizer right after lukewarm baths, use mild soap-free cleansers, wear breathable cotton clothing, and avoid scratching.',
   'See a doctor if itching disturbs sleep, cracks start oozing, or home care does not calm the flare within 1-2 weeks.'),
  ('eczema', 'moderate', 'see_doctor_soon', 'Flare-up management',
   'Keep skin well moisturized and avoid known triggers like sweat, dust, and fragranced products. A doctor can recommend safe anti-inflammatory creams.',
   'See a doctor promptly if skin becomes hot, oozes yellow fluid, forms crusts, or spreads rapidly.'),

  ('tinea', 'mild', 'self_care', 'Antifungal skin care',
   'Keep the affected area clean and thoroughly dry, especially in skin folds. Avoid sharing towels, clothes, or bedding; over-the-counter antifungal cream may help.',
   'See a doctor if the ring-shaped rash spreads, returns after treatment, or involves the scalp or nails.'),
  ('tinea', 'moderate', 'see_doctor_soon', 'Widespread fungal rash guidance',
   'Keep areas dry and wash clothing and bedding in hot water. Larger or stubborn fungal infections often require prescription antifungal medicine.',
   'Consult a doctor if multiple body areas are affected, swelling/pus appears, or it worsens despite care.'),

  ('scabies', 'mild', 'see_doctor_soon', 'Treat mites and close contacts',
   'Scabies usually needs prescription anti-scabies lotion applied properly, plus washing bedding and clothes used in the past 3 days. Household contacts often need treatment at the same time.',
   'See a doctor promptly to confirm scabies and get proper treatment for you and close contacts.'),
  ('scabies', 'moderate', 'see_doctor_soon', 'Urgent household & itch care',
   'Avoid scratching to prevent secondary bacterial infection, launder shared linens in hot water, and seek clinical treatment for everyone with close contact.',
   'See a doctor right away if sores develop pus, crusting, fever, or severe night-time itching.'),

  ('impetigo', 'mild', 'see_doctor_soon', 'Prevent spread & get targeted care',
   'Keep sores gently washed and loosely covered, wash hands often, and do not share towels or pillows. Bacterial impetigo often needs a prescribed antibiotic ointment.',
   'See a doctor within 1-2 days, or sooner if sores spread quickly or a child develops fever.'),
  ('impetigo', 'moderate', 'see_doctor_soon', 'Contagious bacterial infection care',
   'Keep lesions covered and avoid school or close contact until assessed. Oral or topical prescription antibiotics are commonly needed.',
   'Seek urgent medical care if redness spreads rapidly, skin becomes hot and swollen, or fever develops.'),

  ('melasma', 'mild', 'self_care', 'Daily sun protection',
   'Use broad-spectrum SPF 30+ sunscreen daily, wear a wide-brimmed hat outdoors, and use gentle skincare without irritating bleaches.',
   'Consult a dermatologist if patches darken rapidly, look asymmetrical/raised, or bother you cosmetically.'),
  ('melasma', 'moderate', 'self_care', 'Dermatologist-guided pigment care',
   'Strict daily sun and visible-light protection is essential. Avoid unregulated whitening creams that can thin or worsen skin.',
   'See a dermatologist for safe prescription lightening options or if any spot changes shape or bleeds.'),

  ('folliculitis', 'mild', 'self_care', 'Warm compress & friction reduction',
   'Apply a clean warm compress for 10-15 minutes, wear loose breathable clothing, avoid shaving over bumpy areas, and keep skin clean and dry.',
   'See a doctor if bumps become large painful boils, spread, or last longer than a week.'),
  ('folliculitis', 'moderate', 'see_doctor_soon', 'Inflamed follicle evaluation',
   'Stop shaving or waxing the area and avoid oily topical products. A doctor can check whether antibacterial or antifungal treatment is needed.',
   'Consult a doctor soon if nodules grow deep and painful, drain pus, or are accompanied by fever.'),

  ('psoriasis', 'mild', 'see_doctor_soon', 'Moisturize & gentle scale care',
   'Keep plaques moisturized with thick fragrance-free creams and avoid picking scales, which can worsen flares. Mild sunlight and stress reduction may help.',
   'See a doctor for a confirmed plan, especially if plaques spread or cause joint stiffness.'),
  ('psoriasis', 'moderate', 'see_doctor_soon', 'Medical psoriasis management',
   'Extensive or thick plaques benefit from doctor-prescribed topical or systemic therapies. Never stop prescribed treatments abruptly without advice.',
   'Seek medical care promptly if redness covers large body areas, pustules appear, or joints ache and swell.'),

  ('urticaria', 'mild', 'self_care', 'Cool relief & trigger tracking',
   'Apply cool compresses, wear loose clothing, avoid hot showers and scratching, and note recent foods, medicines, or stressors that may trigger welts.',
   'See a doctor if hives keep returning for more than a few days or interfere with daily life.'),
  ('urticaria', 'moderate', 'see_doctor_urgently', 'Watch closely for allergic reactions',
   'Avoid any suspected trigger immediately and monitor closely for swelling of the face, lips, tongue, or breathing difficulty.',
   'Go to the emergency room immediately if you have trouble breathing, throat tightness, dizziness, or lip/eye swelling.')
)
INSERT INTO guidance_recommendations (condition_id, severity, urgency, title, advice, see_doctor_when)
SELECT c.condition_id, s.severity::severity_level, s.urgency::urgency_level, s.title, s.advice, s.see_doctor_when
FROM specs s
JOIN skin_conditions c ON c.code = s.code
ON CONFLICT (condition_id, severity) DO UPDATE
SET urgency         = EXCLUDED.urgency,
    title           = EXCLUDED.title,
    advice          = EXCLUDED.advice,
    see_doctor_when = EXCLUDED.see_doctor_when;

-- 4. Ensure every remaining active skin condition has at least mild & moderate guidance.
INSERT INTO guidance_recommendations (condition_id, severity, urgency, title, advice, see_doctor_when)
SELECT condition_id,
       'mild'::severity_level,
       'self_care'::urgency_level,
       'General skin care guidance',
       'Keep the area clean and dry, avoid scratching or harsh chemicals, and avoid sharing towels or bedding. This is a screening result, not a diagnosis.',
       'See a doctor if it spreads, becomes painful, bleeds, oozes, or does not improve within 1-2 weeks.'
FROM skin_conditions
ON CONFLICT (condition_id, severity) DO NOTHING;

INSERT INTO guidance_recommendations (condition_id, severity, urgency, title, advice, see_doctor_when)
SELECT condition_id,
       'moderate'::severity_level,
       'see_doctor_soon'::urgency_level,
       'Prompt clinical check recommended',
       'Because of the reported itch intensity or swelling, avoid self-medicating with leftover steroid or antibiotic creams and have a healthcare professional examine the skin.',
       'Seek urgent care if you develop fever, rapidly spreading redness, pus, severe pain, or facial/breathing swelling.'
FROM skin_conditions
ON CONFLICT (condition_id, severity) DO NOTHING;

-- 5. Allow medical_reviewer to read all medical_reviews (so reviewers see prior reviews on a case).
DROP POLICY IF EXISTS reviews_select ON medical_reviews;
CREATE POLICY reviews_select ON medical_reviews
    FOR SELECT TO app_rw_group
    USING (app_role() IN ('administrator', 'medical_reviewer')
           OR EXISTS (SELECT 1 FROM scan_records s
                      WHERE s.scan_id = medical_reviews.scan_id
                        AND s.user_id = app_user_id()));

-- 6. Allow app_rw_group (used by admin endpoints when DB_REPORT_USER is unset)
--    to query the de-identified monthly statistics view v_condition_stats.
GRANT SELECT ON skin_classification_schema.v_condition_stats TO app_rw_group;

COMMIT;
