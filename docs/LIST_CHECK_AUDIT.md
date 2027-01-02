# List checks and bundled checks: audit and changes (2026-12-14)

Companion to section 8zh of [MODEL_REPORT.md](MODEL_REPORT.md). Nothing here is committed.

## What was flagged

| Group | Checks | Done |
|---|---|---|
| Real lists (3 or more things that must all be named), core | 73 | now "any 2" |
| Two processes or state changes in one check (Class 6 to 8) | 13 | 4 split, 9 left as one check |
| Other required checks the new lint rule flags, core key points | 140 | left as they are |
| The same in supporting or extra key points (these never decide a pass) | 39 | left as they are |

## Shape of the change

A list that was one required check:

```json
"passRule": "allRequired",
"checks": [{ "id": "chk_g6ch2_five_names", "criterion": "Names the five oceans: Pacific, Atlantic, Indian, Arctic and Southern.", "isRequired": true, "lexical": "never" }]
```

is now one check per item, any two of which pass the key point:

```json
"passRule": "minCount:2",
"checks": [
  { "id": "chk_g6ch2_five_names_1", "criterion": "Names the Pacific Ocean as one of the five oceans.", "isRequired": false, "lexical": "never" },
  { "id": "chk_g6ch2_five_names_2", "criterion": "Names the Atlantic Ocean as one of the five oceans.", "isRequired": false, "lexical": "never" }
]
```

- A list that shared its key point with another required check moved to a new key point (id ending `b`), so the other check is still required.
- An optional check that shared a key point with a list moved to an unscored key point (`role: extra`, `passRule: minCount:0`), so it cannot count toward the two.
- A split keeps `allRequired` and replaces one check with two or three (ids ending `_a`, `_b`, `_c`).
- The combined check's word-match rule was dropped; the new checks are judged by the model only.

## Swift change

- `RubricMatrix.exampleItems(in:)` and `examplesNamed(in:topic:by:)` count how many of a criterion's "such as" examples an answer names.
- `GradingCoordinator.openNamedExamples`: a core required check the model refused, where the answer names two or more examples, is left open so the app asks a follow-up. It never passes anything. `RuleEngine.swift` is unchanged.
- `RubricMatrix.confirmNamedItems`: in a "name any two" point where the model has accepted one item, items listed with it ("the Pacific and Atlantic oceans") are ticked, and so are items left uncertain that a statement of the answer names.
- `RubricMatrix.hearsEveryPart` is unchanged; section 8zh gives the measurement.

## Lists changed to "any 2"

| Check | Class | Before | Now |
|---|---|---|---|
| `chk_g6ch11_names` | 6 Civics ch11 | Names the institutions: Gram Panchayat (village), Panchayat Samiti (block) and Zila Parishad (district). | 3 checks |
| `chk_g6ch14_three_sectors` | 6 Economics ch14 | Names the three main sectors: primary, secondary and tertiary. | 3 checks (own key point) |
| `chk_g6c4_cardinal` | 6 Geography ch1 | Names the four cardinal directions: north, east, south and west. | 4 checks |
| `chk_g6c4_intermediate` | 6 Geography ch1 | Names the intermediate directions: northeast, southeast, southwest and northwest. | 4 checks |
| `chk_g6ch2_five_names` | 6 Geography ch2 | Names the five oceans: Pacific, Atlantic, Indian, Arctic and Southern. | 5 checks |
| `chk_g6ch3_three_types` | 6 Geography ch3 | Names the three broad categories of landforms: mountains, plateaus and plains. | 3 checks |
| `chk_g6ch3_mountain_features` | 6 Geography ch3 | Names the features of a mountain: a broad base, steep slopes and a narrow summit. | 3 checks (own key point) |
| `chk_g6ch5_name_sources` | 6 History ch5 | Names the sources of India’s ancient names: texts, accounts of travellers and pilgrims, and inscriptions. | 3 checks |
| `chk_g6ch7_four_vedas` | 6 History ch7 | Names the four Vedas: Ṛig, Yajur, Sāma and Atharva. | 4 checks (own key point) |
| `chk_g6s11_fossil_def` | 6 science ch11 | Names the fossil fuels: petroleum, natural gas and coal. | 3 checks (own key point) |
| `chk_g6s3_major_nutrients` | 6 science ch3 | Names the major nutrients: carbohydrates, proteins, fats, vitamins and minerals. | 5 checks |
| `chk_g7ch10_core_parts` | 7 Civics ch10 | Names the three core aspects: Fundamental Duties, Fundamental Rights and the Directive Principles of State Policy. | 3 checks |
| `chk_g7ch18_t3c1_1_1` | 7 Civics ch18 | Names the three pillars of government as the legislature, executive and judiciary. | 3 checks (own key point) |
| `chk_g7ch1_five_regions` | 7 Geography ch1 | Names the five regions: the great mountain zone, the plains, the desert region, the southern peninsula and the islands. | 5 checks (optional check moved out) |
| `chk_g7ch1_three_ranges` | 7 Geography ch1 | Names the three ranges: Himadri, Himachal and Shivalik. | 3 checks |
| `chk_g7ch13_t1c1_1_2` | 7 Geography ch13 | Names farming, animal husbandry, forestry and horticulture as parts of agriculture. | 4 checks (own key point) |
| `chk_g7ch13_t2c1_3_1` | 7 Geography ch13 | Names the three cropping seasons kharif, rabi and zaid. | 3 checks (optional check moved out) |
| `chk_g7ch14_t2c3_1_1` | 7 Geography ch14 | Names the three schools Theravāda, Mahāyāna and Vajrayāna. | 3 checks (optional check moved out) |
| `chk_g7ch2_five_elements` | 7 Geography ch2 | Names the five elements of weather: temperature, precipitation, atmospheric pressure, wind and humidity. | 5 checks |
| `chk_g7ch15_t2c1_1_2` | 7 History ch15 | Names the three parties as the Pālas, the Gurjara-Pratīhāras and the Rāṣhṭrakūṭas. | 3 checks (own key point) |
| `chk_g7ch16_t1c2_3_2` | 7 History ch16 | Names his works Līlāvatī, Bījagaṇita and Siddhāntaśhiromaṇi. | 3 checks (own key point) |
| `chk_g7ch4_four_varnas` | 7 History ch4 | Names the four varṇas: Brahmins, Kshatriyas, Vaishyas and Shudras. | 4 checks (optional check moved out) |
| `chk_g7ch4_three_kingdoms` | 7 History ch4 | Names the three southern kingdoms: the Cholas, the Cheras and the Pāṇḍyas. | 3 checks (optional check moved out) |
| `chk_g7ch6_three_south` | 7 History ch6 | Names the three southern kingdoms: the Cheras, the Cholas and the Pānḍyas. | 3 checks (optional check moved out) |
| `chk_g7ch8_kumbh_places` | 7 History ch8 | Names the four places where the Kumbh Mela is held: Haridwar, Prayagraj, Nashik and Ujjain. | 4 checks (own key point) |
| `chk_g8s13_t2c1_1_1` | 8 science ch13 | Names the hydrosphere, the geosphere and the biosphere and what each contains. | 3 checks |
| `chk_ch4_internal_democracy` | 10 Civics ch4 | Names lack of internal democracy as a challenge: power concentrated in one or few leaders, no membership registers, meetings or regular internal elections. | 4 checks |
| `chk_eco2_unorganised_conditions` | 10 Economics ch2 | Describes unorganised sector conditions: low-paid, irregular, insecure jobs without overtime, paid leave or sick leave. | 4 checks (own key point) |
| `chk_eco4_trade_effects` | 10 Economics ch4 | Names the effects of opening trade: choice of goods rises, prices of similar goods tend to become equal, and producers in different countries compete closely. | 3 checks (own key point) |
| `chk_geo1_human_causes` | 10 Geography ch1 | Names human activities causing land degradation: deforestation, overgrazing, mining and quarrying. | 3 checks |
| `chk_geo1_soil_factors` | 10 Geography ch1 | Names factors in soil formation: relief, parent rock, climate, vegetation and other forms of life, and time. | 5 checks (optional check moved out) |
| `chk_geo2_tiger_threats` | 10 Geography ch2 | Names threats to tigers: poaching for trade, shrinking habitat, depletion of prey base species, or growing human population. | 4 checks (optional check moved out) |
| `chk_geo3_pollutants` | 10 Geography ch3 | Names sources of water pollution: domestic and industrial wastes, chemicals, pesticides and fertilisers used in agriculture, making water hazardous for human use. | 4 checks |
| `chk_geo4_three_seasons` | 10 Geography ch4 | Names the three cropping seasons: rabi, kharif and zaid. | 3 checks (own key point) |
| `chk_geo4_millet_names` | 10 Geography ch4 | Names the important millets: jowar, bajra and ragi. | 3 checks (own key point) |
| `chk_geo4_fibre_four` | 10 Geography ch4 | Names the four major fibre crops: cotton, jute, hemp and natural silk. | 4 checks (own key point) |
| `chk_geo4_inst_reforms` | 10 Geography ch4 | Names institutional reforms given priority after Independence: collectivisation, consolidation of holdings, cooperation and abolition of zamindari. | 4 checks (optional check moved out) |
| `chk_geo6_ag_sell` | 10 Geography ch6 | Names products sold to farmers such as irrigation pumps, fertilisers, insecticides, pesticides, PVC pipes, machines and tools. | 5 checks (own key point) |
| `chk_geo6_al_props` | 10 Geography ch6 | Names properties of aluminium: light, resistant to corrosion, a good conductor of heat, malleable, and strong when mixed with other metals. | 5 checks (optional check moved out) |
| `chk_geo6_fert_types` | 10 Geography ch6 | Names the fertilizers produced: nitrogenous fertilizers (mainly urea), phosphatic fertilizers, ammonium phosphate (DAP) and complex fertilizers with N, P and K. | 4 checks |
| `chk_geo6_cem_raw` | 10 Geography ch6 | Names the bulky and heavy raw materials: limestone, silica and gypsum. | 3 checks (optional check moved out) |
| `chk_geo6_pol_four` | 10 Geography ch6 | Names the four types of pollution caused by industries: air, water, land and noise. | 4 checks (own key point) |
| `chk_hist2_belong_culture` | 10 History ch2 | Names cultural processes that helped: history and fiction, folklore and songs, popular prints and symbols. | 3 checks (own key point) |
| `chk_hist3_tech_inventions` | 10 History ch3 | Names railways, steamships and the telegraph as important inventions of the nineteenth century. | 3 checks (own key point) |
| `chk_sci10c2_bp_uses` | 10 science ch2 | States uses of bleaching powder: bleaching cotton, linen, wood pulp and washed clothes, as an oxidising agent, and to make drinking water free from germs. | 3 checks |
| `chk_sci10c2_ws_uses` | 10 science ch2 | States uses of washing soda: glass, soap and paper industries, making borax, domestic cleaning, and removing permanent hardness of water. | 4 checks |
| `chk_sci10c5_lp_four` | 10 science ch5 | Names the essential life processes: nutrition (taking in food), respiration (using oxygen to break down food), transport of materials, and excretion of waste products. | 4 checks |
| `chk_sci10c7_rh_methods` | 10 science ch7 | Lists contraceptive methods: mechanical barriers (condoms), hormonal pills that stop release of eggs, devices placed in the uterus (loop, copper-T), and surgical blocking of the vas deferens or fallopian tube, with possible side effects. | 4 checks |
| `chk_sci9c11_vp_examples` | 9 science ch11 | Gives examples: potato and ginger sprout from underground stems without seeds, stem cuttings of money plant and sugarcane grow into new plants, and Bryophyllum leaves sprout plantlets. | 3 checks |
| `chk_sci9c11_fe_parts` | 9 science ch11 | Names the parts: a pair of ovaries, oviducts (fallopian tubes), a uterus and a vagina. | 4 checks |
| `chk_sci9c11_sm_methods` | 9 science ch11 | Names contraceptive methods: barriers such as condoms or vaginal covers that stop sperm reaching the egg, oral pills that alter hormones and the release of eggs, and intra-uterine devices such as copper-T placed in the uterus. | 3 checks |
| `chk_sci9c12_bio_roles` | 9 science ch12 | Gives roles of organisms: algae release most of our oxygen, fungi and bacteria decompose waste and make soil fertile, birds, bees and bats pollinate flowers, and plants capture sunlight to make food. | 4 checks |
| `chk_sci9c12_cr_list` | 9 science ch12 | Lists criteria: external features (shape, size, body organisation), mode of nutrition (autotrophic or heterotrophic) and internal structures (skeletal patterns, organs, tissues). | 3 checks |
| `chk_sci9c12_fk_names` | 9 science ch12 | Names Whittaker's five kingdoms: Monera, Protista, Fungi, Plantae and Animalia. | 5 checks |
| `chk_sci9c12_ve_five` | 9 science ch12 | Names the five vertebrate groups: fish, amphibians, reptiles, birds and mammals, based on broad patterns of habitat use, body covering and reproduction. | 5 checks |
| `chk_sci9c12_ad_examples` | 9 science ch12 | Gives examples: fins and gills let fish move and breathe in water, feathers and hollow bones make flight possible in birds, and fat storage in camels and thick fur in polar bears support survival in extreme conditions. | 3 checks |
| `chk_sci9c13_rs_actions` | 9 science ch13 | Lists actions that help restore the balance: conserving energy, switching to renewable energy like solar and wind, planting trees, saving water and sustainable farming. | 5 checks |
| `chk_sci9c2_mic_features` | 9 science ch2 | Names the three features improved: resolution (clarity), contrast (difference in brightness between parts of an object) and magnification. | 3 checks |
| `chk_sci9c2_pk_three` | 9 science ch2 | Names the three basic parts of most cells: the plasma membrane, the cytoplasm and the nucleus. | 3 checks |
| `chk_sci9c3_mer_ways` | 9 science ch3 | Names the three kinds of plant growth: increase in length, increase in girth (thickness of stem), and regrowth after cutting or grazing. | 3 checks |
| `chk_sci9c3_xyl_parts` | 9 science ch3 | Names the cells of xylem: tracheids, vessels, xylem parenchyma and xylem fibres. | 4 checks (optional check moved out) |
| `chk_sci9c3_ner_parts` | 9 science ch3 | Names the three main parts of a neuron: the cell body (contains the nucleus), dendrites (receive signals) and an axon (carries messages away, ending at axon terminals). | 3 checks |
| `chk_sci9c4_ke_five` | 9 science ch4 | Names the five quantities related by the kinematic equations: displacement, time interval, initial velocity, final velocity and acceleration. | 5 checks |
| `chk_sci9c4_brk_factors` | 9 science ch4 | Names what the stopping distance depends on: the velocity when braking, the road surface, the braking capacity, and the driver's reaction time. | 4 checks |
| `chk_sci9c7_lev_parts` | 9 science ch7 | Names the parts of a lever: fulcrum (fixed point), load (force to be overcome) and effort (force applied), with the load arm and effort arm being their distances from the fulcrum. | 3 checks |
| `chk_sci9c9_wc_examples` | 9 science ch9 | Gives examples: hydrogen (valency 1) and chlorine (1) give HCl, hydrogen (1) and sulfur (2) give H2S, and carbon (4) and chlorine (1) give CCl4. | 3 checks |
| `chk_ss9b6_en_tasks` | 9 ss2 ch6 | Lists what an entrepreneur does: identifies a problem and solves it innovatively, combines factors of production, takes risks with money and time, makes key decisions about the business and contributes to society, driven by passion and a commitment to creating value. | 5 checks |
| `chk_ss9a1_di_four` | 9 ss ch1 | States the four core disciplines and what each studies: Geography (the Earth and people-environment relationships), History (the human past and change), Political Science (governance, power, rights and responsibilities), Economics (how societies produce, distribute and use resources). | 4 checks |
| `chk_ss9a2_al_glacier` | 9 ss ch2 | Names glacial landforms: U-shaped valleys, cirques, aretes, hanging valleys and fjords from erosion, and moraines (till deposited when a glacier melts). | 6 checks |
| `chk_ss9a5_pi_examples` | 9 ss ch5 | Gives examples of the aspiration to subcontinental authority: Aśhoka's edict on Jambudvīpa, the Chera king Nedunjeral Adan reaching the Himalayas, and the Chola Rajendra I taking the title Gangaikonda after conquering along the Ganga. | 3 checks |
| `chk_ss9a5_sg_seven` | 9 ss ch5 | Lists Kauṭilya's seven constituents of the state (king, ministers, territory, forts, treasury, army, allies) and states that the state functions effectively only when they are properly integrated. | 7 checks |
| `chk_ss9a6_fr_rights` | 9 ss ch6 | Names the six Fundamental Rights (equality, freedom, against exploitation, freedom of religion, cultural and educational rights, constitutional remedies), which are enforceable in courts through Articles 32 and 226, indivisible and inalienable, subject to reasonable restrictions. | 6 checks |
| `chk_ss9a7_fi_initiatives` | 9 ss ch7 | Names ECI inclusion measures: accessibility and technology-assisted inclusion for persons with disabilities, senior citizens, transgender persons and tribal groups, voting from home for those above 85 and PwDs (2024), and apps such as cVIGIL (report code violations), Saksham and the Voter Helpline. | 6 checks |

## Checks split

Each of these stopped a wrong or half answer that the single check had accepted.

| Check | Class | Before | Now, with the textbook words for each part |
|---|---|---|---|
| `chk_g6s8_heating_cooling` | 6 science ch8 | States that heat is supplied to change ice into water and water into water vapour, and cooling changes water into ice. | 1. States that heat is supplied to change ice into water. *"If we have to change ice into water"*<br>2. States that heat is supplied to change water into water vapour. *"water, and water into water vapour, we have to supply heat to it"*<br>3. States that cooling water changes it into ice. *"placing water in a cold environment, such as a freezer"* |
| `chk_g7s7_t2c2_1_1` | 7 science ch7 | States that soil heats and cools faster than water. | 1. States that soil heats up faster than water. *"Soil heats up faster than water"*<br>2. States that soil cools down faster than water. *"the soil cools faster than water"* |
| `chk_g7s7_t3c1_2_1` | 7 science ch7 | States that light colours reflect heat and dark colours absorb more. | 1. States that light colours reflect heat. *"Light-coloured clothes reflect most of the heat"*<br>2. States that dark colours absorb more heat. *"absorb more heat"* |
| `chk_g7s9_t3c1_3_1` | 7 science ch9 | States that breathing is physical and respiration chemical. | 1. States that breathing is a physical process. *"Breathing is a physical process"*<br>2. States that respiration is a chemical process. *"respiration is a chemical process"* |

Added later the same day, after trap answers showed the single check passing half and wrong statements:

| Check | Class | Before | Now, with the textbook words for each part |
|---|---|---|---|
| `chk_g6s11_composition` | 6 science ch11 | States that air is a mixture of gases, mostly nitrogen, with oxygen next. | 1. States that air is a mixture of gases. *"The air which surrounds the Earth is a mixture of gases"*<br>2. States that air is mostly nitrogen, with oxygen next. *"Out of 100 parts, 78 are nitrogen, 21 are oxygen"* |
| `chk_sci10c12_ml_properties` | 10 science ch12 | States that closely spaced (crowded) field lines indicate a stronger field, and that no two field lines cross because the compass needle cannot point in two directions at one point. | 1. States that closely spaced (crowded) field lines indicate a stronger field. *"greater where the field lines are crowded"*<br>2. States that no two field lines cross each other. *"No two field-lines are found to cross each other."* (The reason is no longer required.) |

## Splits tried and undone

These nine were split and then put back to the single check (decided on 2026-12-14). In testing they stopped no wrong
answer that the single check had accepted, and two correct answers were lost to them.

`chk_g6ch3_sediments`, `chk_g7ch3_wind_masses`, `chk_g7s5_t2c2_1_1`, `chk_g7s5_t2c2_1_1_b`, `chk_g7s7_t2c1_1_1`, `chk_g7s7_t4c1_1_1`, `chk_g8s13_t3c2_2_1`, `chk_g8s7_t2c2_1_1`, `chk_g8s7_t2c2_2_1`.

## Lists deliberately kept whole

| Check | Reason |
|---|---|
| `chk_g7ch18_t1c1_1_1` | all four features together make a state |
| `chk_sci9c11_fl_four` | a complete flower needs all four parts |
| `chk_g7s5_t2c1_3_1` | burning needs all three conditions |
| `chk_g6ch11_three_tiers` | the order of the tiers is the point |
| `chk_g6s10_mosquito_stages` | the order of the stages is the point |
| `chk_g6s10_frog_stages` | the order of the stages is the point |
| `chk_g6s12_eight_planets` | the order of the planets is the point |
| `chk_sci9c3_hier_order` | the order of organisation is the point |
| `chk_g6s4_iron_nickel_cobalt` | naming any one already counts |
| `chk_sci9c12_cr_list2` | only two criteria |
| `chk_ss9b5_pf_pillars` | asks for explanations as well as names |

## Other required checks that read like a list

These state something about the things they mention (a process, a comparison, a rule), or give examples joined by "or". Splitting them into "any 2" would pass an answer that has not said the claim, so they are unchanged.

| Check | Class | Key point | Criterion |
|---|---|---|---|
| `chk_g6ch11_three_tiers` | 6 Civics ch11 | core | Names the three tiers of Panchayati Raj from bottom up: village, block and district. |
| `chk_g6ch6_crafts_trade` | 6 History ch6 | core | Names crafts and trade, internal and external, as characteristics of a civilisation. |
| `chk_g6s10_mosquito_stages` | 6 science ch10 | core | Names the four stages of a mosquito’s life cycle in order: egg, larva, pupa and adult. |
| `chk_g6s10_frog_stages` | 6 science ch10 | core | Names the stages of a frog’s life cycle: egg, tadpole, froglet and adult frog. |
| `chk_g6s12_eight_planets` | 6 science ch12 | core | Names the eight planets in order from the Sun: Mercury, Venus, Earth, Mars, Jupiter, Saturn, Uranus and Neptune. |
| `chk_g6s8_three_states` | 6 science ch8 | core | Names the three states of water: solid (ice), liquid (water) and gas (water vapour). |
| `chk_g7ch18_t1c1_1_1` | 7 Civics ch18 | core | Names the four features of a state: a defined territory, a permanent population, a government and sovereignty. |
| `chk_g7ch9_source_authority` | 7 Civics ch9 | core | States that governments differ in the source of authority: the people in a democracy, religious beliefs and religious heads in a theocracy. |
| `chk_g7ch9_problems` | 7 Civics ch9 | core | Names problems that democracies face, such as corruption or a wide gap between rich and poor. |
| `chk_g7ch13_t5c2_2_1` | 7 Geography ch13 | core | Names long-term harms of intensive farming, such as impoverished soil, depleted groundwater, or soil and water polluted by pesticides and fertilisers. |
| `chk_g7s1_t1c2_2_1` | 7 science ch1 | core | States that some changes can be reversed and others cannot. |
| `chk_g7s5_t2c1_3_1` | 7 science ch5 | core | Names fuel, oxygen and heat reaching the ignition temperature. |
| `chk_g8s2_t3c2_3_1` | 8 science ch2 | supporting | Says that some microbes give out oxygen and others give a useful fuel gas. |
| `chk_ch2_shared_ideals` | 10 Civics ch2 | supporting | Mentions that the spirit of federalism, respect for diversity and the desire for living together became shared ideals. |
| `chk_ch3_reservation_act_2023` | 10 Civics ch3 | supporting | Mentions the Nari Shakti Vandan Adhiniyam (Women's Reservation Act, 2023), giving 33 per cent reservation for women in the Lok Sabha and State Legislative Assemblies. |
| `chk_ch3_form_violence` | 10 Civics ch3 | supporting | Names communal violence, riots and massacres (for example at the time of Partition) as the ugliest form of communalism. |
| `chk_ch3_socioeconomic_changes` | 10 Civics ch3 | core | Names socio-economic changes such as economic development, urbanisation, literacy and education, occupational mobility or the weakening of landlords. |
| `chk_ch3_other_factors` | 10 Civics ch3 | core | Names other factors that decide elections, such as attachment to parties, economic interests, or people's assessment of the government's performance and of leaders. |
| `chk_ch4_dynastic` | 10 Civics ch4 | core | Names dynastic succession as a challenge: top positions controlled by members of one family, unfair to other members and bad for democracy. |
| `chk_eco1_other_goals` | 10 Economics ch1 | core | Names non-income goals such as equal treatment, freedom, security or respect of others, and explains that quality of life depends on non-material things too. |
| `chk_eco2_two_kinds_services` | 10 Economics ch2 | supporting | Explains that only part of the service sector is growing: a few services employ highly skilled workers, while many small shopkeepers, repair persons and transport persons barely earn a living. |
| `chk_eco2_who_vulnerable` | 10 Economics ch2 | core | Names vulnerable unorganised workers, such as landless labourers, small and marginal farmers or artisans (rural) or casual workers, street vendors or rag pickers (urban). |
| `chk_eco3_early_money` | 10 Economics ch3 | supporting | Mentions earlier forms of money such as grains and cattle, and then gold, silver and copper coins. |
| `chk_eco3_rbi_supervises` | 10 Economics ch3 | core | Explains how the RBI supervises formal lenders: monitoring cash balances, ensuring loans to small cultivators and small borrowers, or requiring banks to report their lending. |
| `chk_eco3_shg_idea` | 10 Economics ch3 | core | Explains the basic idea of SHGs: organising the rural poor, especially women, into small groups that pool their savings and lend to members. |
| `chk_eco4_where_mncs_locate` | 10 Economics ch4 | supporting | Explains where MNCs set up production: close to markets, with low-cost skilled and unskilled labour, assured factors of production, or favourable government policies. |
| `chk_eco4_people_movement` | 10 Economics ch4 | supporting | Mentions that goods, services, investments and technology move between countries, but movement of people has not increased much because of restrictions. |
| `chk_eco4_not_everyone` | 10 Economics ch4 | core | States that not everyone has benefited: people with education, skill and wealth used the new opportunities best, while many have not shared the benefits. |
| `chk_eco5_reji_case` | 10 Economics ch5 | core | Describes Reji Mathew's case: crippled by improper anaesthesia, the National Commission held the hospital responsible for medical negligence and ordered compensation. |
| `chk_eco5_right_to_info` | 10 Economics ch5 | core | Explains the right to information: consumers have the right to be informed about the particulars of goods they buy, such as ingredients, price, batch number, date of manufacture and expiry date. |
| `chk_eco5_redressal_problems` | 10 Economics ch5 | core | Names problems of the consumer redressal process: cumbersome, expensive and time consuming, needing lawyers, no cash memos as evidence, or mostly small retail sales. |
| `chk_geo1_agenda21` | 10 Geography ch1 | supporting | Explains Agenda 21: combating environmental damage, poverty and disease through global co-operation, with every local government drawing its own local Agenda 21. |
| `chk_geo1_nsa_varies` | 10 Geography ch1 | core | States that net sown area varies greatly between states: over 80 per cent in Punjab and Haryana, under 10 per cent in Arunachal Pradesh, Mizoram, Manipur and the Andaman and Nicobar Islands. |
| `chk_geo1_black_properties` | 10 Geography ch1 | core | Describes black soil properties: clayey, with a high capacity to hold moisture, rich in calcium carbonate, magnesium, potash and lime. |
| `chk_geo2_life_support` | 10 Geography ch2 | core | States that conservation preserves ecological diversity and our life support systems: water, air and soil. |
| `chk_geo2_unclassed` | 10 Geography ch2 | core | Describes unclassed forests: other forests and wastelands belonging to government, private individuals and communities. |
| `chk_geo2_beej_bachao` | 10 Geography ch2 | supporting | Mentions the Beej Bachao Andolan in Tehri or Navdanya, showing diversified crop production without synthetic chemicals is possible and economically viable. |
| `chk_geo3_why_conserve_water` | 10 Geography ch3 | core | Gives reasons to conserve water: safeguarding from health hazards, ensuring food security, continuing livelihoods and productive activities, or preventing degradation of natural ecosystems. |
| `chk_geo3_pmksy` | 10 Geography ch3 | core | Explains PMKSY: protective irrigation for all farms, expanding assured irrigation (har khet ko pani) and improving water use efficiency (per drop more crop). |
| `chk_geo4_prim_features` | 10 Geography ch4 | core | Describes primitive subsistence farming: small patches of land, primitive tools like hoe, dao and digging sticks, and family or community labour. |
| `chk_geo4_insurance_credit` | 10 Geography ch4 | core | Names support measures such as crop insurance against drought, flood or disease, and Grameen banks and cooperatives giving loans at lower rates of interest. |
| `chk_geo6_cot_location` | 10 Geography ch6 | core | Names factors that localised it: availability of raw cotton, market, transport including ports, labour and moist climate. |
| `chk_geo6_ctrl_water` | 10 Geography ch6 | core | Names steps to reduce water pollution: reusing and recycling water in successive stages, harvesting rainwater, or treating hot water and effluents before releasing them. |
| `chk_geo6_ctrl_phases` | 10 Geography ch6 | core | States that effluents are treated in three phases: primary (mechanical), secondary (biological) and tertiary (biological, chemical and physical, involving recycling). |
| `chk_geo7_gauge_names` | 10 Geography ch7 | core | Names the gauges: broad gauge (1.676 m), metre gauge (1.000 m) and narrow gauge. |
| `chk_hist1_ren_will` | 10 History ch1 | core | Names the essential conditions of being a people: common glories in the past, a common will in the present, and great deeds performed together. |
| `chk_hist1_lib_suffrage` | 10 History ch1 | core | States that equality before the law did not mean universal suffrage: voting rights went only to property-owning men, excluding men without property and all women. |
| `chk_hist2_plant_beaten` | 10 History ch2 | core | States that they never reached their destination: stranded by a railway and steamer strike, they were caught by the police and brutally beaten. |
| `chk_hist3_silk_goods` | 10 History ch3 | core | Names goods that travelled the routes besides silk: Chinese pottery, textiles and spices from India and Southeast Asia, and gold and silver flowing from Europe to Asia. |
| `chk_hist3_trade_home` | 10 History ch3 | supporting | States that Britain's trade surplus in India helped pay the home charges: private remittances home, interest on India's external debt and pensions of British officials. |
| `chk_hist3_ind_debt` | 10 History ch3 | core | States that peasants' indebtedness increased: they used up savings, mortgaged land and sold jewellery, and India became an exporter of gold. |
| `chk_hist3_bw_lesson1` | 10 History ch3 | core | States the first lesson: mass production needs mass consumption, which needs high and stable incomes and full employment, which markets alone cannot guarantee, so governments must intervene. |
| `chk_hist3_bw_lesson2` | 10 History ch3 | core | States the second lesson: full employment could only be achieved if governments had power to control flows of goods, capital and labour. |
| `chk_hist5_nf_forms` | 10 History ch5 | supporting | Names other new literary forms: lyrics, short stories and essays about social and political matters. |
| `chk_sci10c10_rb_drops` | 10 science ch10 | core | States that a rainbow is a natural spectrum caused by tiny water droplets acting like prisms: they refract and disperse sunlight, reflect it internally and refract it again, so different colours reach the eye. |
| `chk_sci10c10_ty_size` | 10 science ch10 | core | States that the colour of scattered light depends on the size of the particles: very fine particles scatter mainly blue, larger particles scatter longer wavelengths, and large enough ones may give white light. |
| `chk_sci10c11_dm_series` | 10 science ch11 | core | States the disadvantages of a series circuit: the same current flows through all (unsuitable for appliances needing widely different currents), and if one component fails the circuit breaks and none works. |
| `chk_sci10c11_jh_law` | 10 science ch11 | core | States Joule's law of heating: heat H = I²Rt is directly proportional to the square of the current for a given resistance, to the resistance for a given current and to the time the current flows. |
| `chk_sci10c12_fl_rule` | 10 science ch12 | core | States Fleming's left-hand rule: with the left thumb, forefinger and middle finger mutually perpendicular, forefinger points along the field, middle finger along the current, and thumb along the force or motion. |
| `chk_sci10c13_fc_levels` | 10 science ch13 | core | States the trophic levels: producers first, herbivores (primary consumers) second, small carnivores (secondary consumers) third and larger carnivores (tertiary consumers) fourth. |
| `chk_sci10c13_ef_loss` | 10 science ch13 | core | States that energy is lost at each step: plants capture about 1% of sunlight, and when eaten much energy is lost as heat, some goes into digestion and work, and the rest into growth and reproduction. |
| `chk_sci10c2_ol_examples` | 10 science ch2 | supporting | Names onion, vanilla and clove as substances tested as olfactory indicators with dilute acid and dilute base. |
| `chk_sci10c4_hc_types` | 10 science ch4 | core | States that compounds with only carbon and hydrogen are hydrocarbons: saturated ones are alkanes, those with double bonds alkenes and those with triple bonds alkynes. |
| `chk_sci10c4_fg_examples` | 10 science ch4 | supporting | Names some functional groups, such as alcohol, aldehyde, ketone, carboxylic acid and the halo group. |
| `chk_sci10c5_ev_three` | 10 science ch5 | core | States the events of photosynthesis: chlorophyll absorbs light energy, light energy is converted to chemical energy while water is split into hydrogen and oxygen, and carbon dioxide is reduced to carbohydrates. |
| `chk_sci10c5_st_guard` | 10 science ch5 | core | States that guard cells control the pore: they swell when water flows in, opening the stomatal pore, and the pore closes when the guard cells shrink. |
| `chk_sci10c5_gp_paths` | 10 science ch5 | supporting | States that food in cells provides energy, with some organisms using oxygen to break glucose down completely into carbon dioxide and water and others using pathways without oxygen. |
| `chk_sci10c5_hc_chambers` | 10 science ch5 | core | States that the heart has different chambers so oxygen-rich and carbon dioxide-rich blood do not mix: the left side receives from the lungs and pumps to the body, the right side receives from the body and pumps to the lungs. |
| `chk_sci10c5_tr_energy` | 10 science ch5 | core | States that translocation uses energy: sucrose is moved into the phloem using ATP, raising osmotic pressure so water enters, and the pressure moves material to tissues with less pressure. |
| `chk_sci10c6_bp_regions` | 10 science ch6 | supporting | Names the three major parts of the brain: the fore-brain, mid-brain and hind-brain. |
| `chk_sci10c6_bp_forebrain` | 10 science ch6 | core | States that the fore-brain is the main thinking part: it receives sensory impulses, interprets them in association areas and sends decisions to motor areas controlling voluntary muscles; a hunger centre tells us we are full. |
| `chk_sci10c7_vp_adv` | 10 science ch7 | core | States the advantages of vegetative propagation: earlier flowering and fruiting, propagating plants that have lost the capacity to produce seeds, and offspring genetically similar to the parent. |
| `chk_sci10c9_rl_laws` | 10 science ch9 | core | States both laws of reflection: the angle of incidence equals the angle of reflection, and the incident ray, normal and reflected ray lie in the same plane; they apply to all reflecting surfaces. |
| `chk_sci10c9_rd_rules` | 10 science ch9 | core | States how the four rays are reflected: parallel ray via the principal focus, ray through the focus emerges parallel, ray through the centre of curvature returns along the same path (it meets the mirror normally), and an oblique ray at the pole reflects at an equal angle. |
| `chk_sci10c9_sn_plane` | 10 science ch9 | supporting | States the first law of refraction: the incident ray, refracted ray and normal at the point of incidence lie in the same plane. |
| `chk_sci10c9_li_rays` | 10 science ch9 | supporting | States the rays used for lens ray diagrams: a ray parallel to the axis goes through the focus, a ray through the focus emerges parallel, and a ray through the optical centre goes straight on undeviated. |
| `chk_sci9c1_sci_symbols` | 9 science ch1 | supporting | States that the magnifying glass symbolises careful observation and the compass reminds us that exploration needs direction: choosing models, asking the right questions and knowing the limits of ideas. |
| `chk_sci9c10_lw_light` | 9 science ch10 | supporting | States that not all waves need a medium: light, a transverse wave, can travel through vacuum, so sunlight and starlight reach the Earth. |
| `chk_sci9c10_se_form` | 9 science ch10 | core | States that sound is a form of energy: the vibrating source transfers energy to the medium, and vibrations and collisions of particles transfer it along. |
| `chk_sci9c10_sp_medium` | 9 science ch10 | core | States that the speed of sound depends on the medium: fastest in solids, slower in liquids and slowest in gases. |
| `chk_sci9c10_ld_loud` | 9 science ch10 | core | States that humans perceive the amplitude of a sound wave as loudness: larger amplitude sounds louder, smaller amplitude softer, and loudness decreases with distance from the source. |
| `chk_sci9c10_ec_echo` | 9 science ch10 | core | Defines an echo: shouting near a mountain, cliff or long corridor, the sound reflects off the hard surface of a distant object and we hear our voice again. |
| `chk_sci9c11_gm_layering` | 9 science ch11 | core | Describes layering: the middle part of a flexible, thin twig is buried in the soil, roots develop in 10 to 15 days, and the twig is then cut from the parent plant. |
| `chk_sci9c11_fl_four` | 9 science ch11 | core | States that a complete flower has four parts: sepals, petals, stamens and pistil. |
| `chk_sci9c11_fl_pistil` | 9 science ch11 | core | States that the pistil is the female part with three subparts: the stigma at the tip, the style (a thin tube joining stigma to ovary) and the ovary containing ovules, each with an egg cell. |
| `chk_sci9c11_pl_wind` | 9 science ch11 | core | Describes wind pollination in wheat, maize and rice: pollen grains are light and small and produced in large numbers, and the stigma is long and feathery to trap them. |
| `chk_sci9c11_pl_insect` | 9 science ch11 | core | Describes insect pollination: flowers are often brightly coloured, produce nectar and fragrance to attract pollinators, and the pollen grains are large, sticky or spiny to attach to the insect's body while the stigma is sticky. |
| `chk_sci9c11_ef_internal` | 9 science ch11 | core | Defines internal fertilisation: in reptiles, birds and mammals fertilisation takes place inside the body of the female. |
| `chk_sci9c12_hs_example` | 9 science ch12 | supporting | Gives examples of endemic species found only in India: Nilgiri tahr, Lion-tailed macaque, Nepenthes khasiana and Neelakurinji. |
| `chk_sci9c12_pr_role` | 9 science ch12 | core | States that protists are an important link in aquatic food chains: some produce oxygen, others serve as food for small animals, and some function as decomposers helping nutrient cycling. |
| `chk_sci9c12_bn_confusion` | 9 science ch12 | supporting | Gives the reason for scientific names: a tiger has different names in Hindi, Tamil, English and French, so people from different regions may be confused. |
| `chk_sci9c12_td_domains` | 9 science ch12 | core | States that based on genetic data Carl Woese proposed in 1977 the three domain system: Bacteria, Archaea and Eukarya, showing that microscopic life forms are far more diverse than believed. |
| `chk_sci9c12_th_roles` | 9 science ch12 | core | States that each species plays an important role: plants produce food and oxygen, animals pollinate flowers and disperse seeds, and microorganisms recycle nutrients. |
| `chk_sci9c13_gh_absorb` | 9 science ch13 | core | States that the atmosphere partly absorbs incoming solar radiation: the ozone layer blocks harmful UV rays, and clouds and other gases absorb some sunlight before it reaches the surface. |
| `chk_sci9c13_gh_trap` | 9 science ch13 | core | States that the atmosphere traps outgoing heat: the surface re-radiates sunlight as infrared and greenhouse gases like CO2, CH4 and water vapour absorb it, preventing it from escaping; without the atmosphere the Earth would be too cold for life. |
| `chk_sci9c13_lw_valley` | 9 science ch13 | core | Explains the valley breeze: by day the sunlit slopes heat faster, the air over them warms and rises creating low pressure, and cooler valley air moves up the slopes to replace it. |
| `chk_sci9c13_wc_cycle` | 9 science ch13 | core | Describes the water cycle: water evaporates from water bodies, condenses into clouds, returns as precipitation (rain, hail or snow) and flows back to the ocean, and some seeps through soil and rocks. |
| `chk_sci9c13_wc_climate` | 9 science ch13 | core | States that climate change is affecting the water cycle: a warmer atmosphere holds more moisture, causing heavier rains in some areas and droughts elsewhere. |
| `chk_sci9c13_cc_backbone` | 9 science ch13 | supporting | States that carbon forms the backbone of life: every protein, carbohydrate, fat and DNA molecule contains carbon. |
| `chk_sci9c13_cc_fast` | 9 science ch13 | core | Describes the fast cycle (days to years): plants convert atmospheric CO2 into glucose by photosynthesis, CO2 returns through respiration, and CO2 returns to the air from dead organisms by decomposition. |
| `chk_sci9c13_nc_steps` | 9 science ch13 | supporting | Names the steps of the nitrogen cycle: nitrogen fixation, assimilation, ammonification, nitrification and denitrification. |
| `chk_sci9c2_golgi_role` | 9 science ch2 | core | States that the Golgi apparatus acts like the cell's post office: it modifies, sorts and packages proteins and/or lipids into vesicles for transport, secretion or lysosome formation. |
| `chk_sci9c2_ct_statements` | 9 science ch2 | core | States the three points of the classical Cell Theory: all organisms are made of one or more cells, the cell is the basic unit of structure and function, and all cells arise from pre-existing cells. |
| `chk_sci9c3_hier_order` | 9 science ch3 | core | Gives the order of organisation: cells form a tissue, tissues form organs, organs form organ systems, and organ systems form an organism. |
| `chk_sci9c3_int_three` | 9 science ch3 | core | Names the three meristems and their jobs: apical (length, at root and shoot tips), lateral (girth, along the circumference of stems) and intercalary (regeneration after cutting, at the base in plants such as grasses). |
| `chk_sci9c3_par_three` | 9 science ch3 | supporting | Names the three simple permanent (supporting) tissues: parenchyma, collenchyma and sclerenchyma. |
| `chk_sci9c3_toti_term` | 9 science ch3 | core | Names this ability of some mature plant cells to undifferentiate, divide and redifferentiate into a new plant as totipotency, similar to a zygote developing into an entire organism. |
| `chk_sci9c5_mix_examples` | 9 science ch5 | supporting | Gives examples of homogeneous mixtures, such as vinegar (acetic acid in water) and aerated drinks like soda (carbon dioxide in water). |
| `chk_sci9c5_cr_natural` | 9 science ch5 | supporting | Gives natural examples of crystals: rock salt, candy sugar (mishri), snowflakes formed when water vapour freezes in air, and frost. |
| `chk_sci9c5_col_size` | 9 science ch5 | core | Compares particle sizes: less than 1 nm in a solution, 1 to 1000 nm in a colloid, and more than 1000 nm in a suspension. |
| `chk_sci9c5_ty_obs` | 9 science ch5 | core | Describes the laser observations: the path was not visible in the solution, but was visible in the suspension and in mixture C (a colloid) because their particles scattered the light. |
| `chk_sci9c6_nf2_law` | 9 science ch6 | core | States Newton's second law: a net force makes an object accelerate in the direction of the net force, with acceleration proportional to the net force and inversely proportional to the mass. |
| `chk_sci9c6_nf3_spring` | 9 science ch6 | core | Describes Activity 6.6: the two spring balances always show the same reading, showing the forces they apply on each other are equal in magnitude and opposite. |
| `chk_sci9c6_nf3_law` | 9 science ch6 | core | States Newton's third law: whenever one object exerts a force on a second object, the second simultaneously exerts an equal and opposite force on the first. |
| `chk_sci9c8_gf_obs` | 9 science ch8 | core | States the observations: most particles passed through undeflected, some were sharply deflected and a few even bounced back; this deflection is called scattering. |
| `chk_sci9c8_iso_h` | 9 science ch8 | supporting | Gives the hydrogen isotopes: each has one proton, deuterium has one neutron and tritium has two neutrons. |
| `chk_sci9c8_ib_example` | 9 science ch8 | core | Gives the example of calcium (20), potassium (19) and argon (18), which have different numbers of protons yet each has a mass number of 40. |
| `chk_sci9c9_lcp_water` | 9 science ch9 | core | Gives the water example: water from any source always contains hydrogen and oxygen in a mass ratio of 1:8, so 9 g of water gives 1 g of hydrogen and 8 g of oxygen. |
| `chk_sci9c9_nm_list` | 9 science ch9 | core | Lists prefixes mono- (1), di- (2), tri- (3), tetra- (4), penta- (5), hexa- (6), and notes that mono- is usually omitted for the first element but used for the second. |
| `chk_sci9c9_wc_steps` | 9 science ch9 | core | Gives the steps: write the symbols of the elements, write their valencies, then cross over the valencies and write them as subscripts after the symbols. |
| `chk_sci9c9_wi_steps` | 9 science ch9 | core | Gives the steps: write the symbol of the cation first and then the anion, write the charges under the symbols, and cross over the charges (only the numbers) to get the formula. |
| `chk_sci9c9_pr_covalent` | 9 science ch9 | core | States that covalent compounds do not conduct electricity: sugar dissolves in water but gives no ions, and camphor and naphthalene also do not conduct. |
| `chk_ss9b1_or_features` | 9 ss2 ch1 | core | Describes the key ocean-floor features: seamounts and guyots, trenches (deepest parts), the volcanic Mid-Ocean Ridge, the flat abyssal plain, the shallow continental shelf rich in life, oil and gas, and the steep continental slope. |
| `chk_ss9b1_wv_coast` | 9 ss2 ch1 | core | States that waves are 'coastal architects': by erosion and sediment transport they form sea caves, arches, stacks and stumps, and by deposition they form beaches. |
| `chk_ss9b1_cu_effects` | 9 ss2 ch1 | core | States how currents affect climate and fishing: the warm Gulf Stream keeps Norwegian waters ice-free despite high latitude, the cold Labrador Current supports sea ice and icebergs at lower latitudes, and where warm and cold currents meet nutrient-rich fishing grounds form. |
| `chk_ss9b1_ew_tsunami` | 9 ss2 ch1 | core | Describes the tsunami warning chain: seismic stations detect undersea earthquakes, tide gauges and radars track the waves, bottom pressure recorders confirm the threat, and alerts go by satellite, SMS and other channels from the Indian Tsunami Early Warning Centre to governments and the public. |
| `chk_ss9b1_ew_india` | 9 ss2 ch1 | supporting | States India's measures: cyclone warning and marine weather services, the National Cyclone Risk Mitigation Project (shelters, warning systems), the Storm Surge Early Warning System by INCOIS and IMD, and the GEMINI device giving fishermen alerts in local languages. |
| `chk_ss9b1_mz_inner` | 9 ss2 ch1 | core | Describes the inner zones: territorial waters (near-complete control, subject to innocent passage by foreign ships that do not threaten peace, order or security) and the contiguous zone up to 24 nautical miles with limited control over customs, fiscal matters and illegal immigration. |
| `chk_ss9b1_mz_outer` | 9 ss2 ch1 | core | Describes the outer zones: the EEZ (to 200 nautical miles under UNCLOS) gives special rights to fish, oil and gas without full ownership of the waters, and the high seas (about 64% of the oceans, global commons) belong to no country and follow flag-state laws. |
| `chk_ss9b2_fg_grass` | 9 ss2 ch2 | core | Describes grasslands as open areas of grass with few trees, found where rainfall is moderate (too little for dense forests): temperate grasslands (prairies, steppes) have fertile farming soil, tropical savannas have scattered trees and large animals, and grasslands support grazing, agriculture and livestock. |
| `chk_ss9b2_aq_value` | 9 ss2 ch2 | supporting | States the value of aquatic biomes: freshwater supports agriculture, drinking water and species like fish and frogs, while marine biomes are biodiverse, store and distribute heat affecting climate, and feed millions. |
| `chk_ss9b2_bd_conserve` | 9 ss2 ch2 | core | States that because biodiversity is unevenly distributed, geography guides conservation: protecting hotspots (Himalaya, Western Ghats, North-East, Andaman and Nicobar) with unique species, choosing protected areas to preserve habitats and prevent fragmentation, and planning wildlife corridors using rivers, mountains and valleys. |
| `chk_ss9b2_fc_challenges` | 9 ss2 ch2 | core | States the challenges of forest dwellers: poor access to healthcare, education and clean water, restrictions and deforestation limiting forest produce (a conflict between conservation laws and survival), economic insecurity, floods, landslides, forest fires and crop damage by wild animals. |
| `chk_ss9b3_bk_resilient` | 9 ss2 ch3 | core | States that Bhakti preserved cultural traditions and was resilient: when temples were restricted or destroyed, devotees used non-material worship such as nām kīrtan, and local songs and community participation (satsang, sankīrtan) made it accessible and hard to suppress, even serving as protest (Chaitanya Mahāprabhu). |
| `chk_ss9b3_bk_inclusion` | 9 ss2 ch3 | supporting | States that Bhakti widened participation: Tulsidas's Rāmcharitmānas in Awadhi made the Rāmāyaṇa accessible to many, women from diverse backgrounds rose as saints, and the use of local languages strengthened shared identities and solidarity. |
| `chk_ss9b3_tp_roles` | 9 ss2 ch3 | core | States that temples were central pillars of socio-economic and political life: economic hubs managing land grants and employing workers, financial institutions for traders, sources of legitimacy for rulers (deities as protectors of the state), and centres of education and culture such as Bharatanatyam. |
| `chk_ss9b4_gg_features` | 9 ss2 ch4 | core | States that good governance depends on government, citizens, media, civil society and the private sector each doing their part, and lists its features: responsiveness, transparency, participation, rule of law, accountability, effectiveness and inclusiveness. |
| `chk_ss9b4_gg_challenges` | 9 ss2 ch4 | supporting | States the challenges to good governance: weak coordination between departments, unequal access to public services, malpractices and misuse of public office, and misinformation and fake news, which need effective institutions, responsible officials and active citizens. |
| `chk_ss9b4_pc_stages` | 9 ss2 ch4 | core | Describes the policy process: a recognised need or problem, study and consultation with experts, stakeholders and the public, drafting and approval, translation into programmes and schemes, implementation, monitoring and evaluation, and use of feedback in a continuous cycle. |
| `chk_ss9b4_ps_def` | 9 ss2 ch4 | core | Distinguishes a policy (a broad goal or direction: what government wants to achieve and why), a programme (the plan or approach for achieving it) and a scheme (a specific action delivering benefits to people): direction, plan and action. |
| `chk_ss9b4_ps_example` | 9 ss2 ch4 | supporting | Illustrates with the National Health Policy 2017: goals such as universal access to quality healthcare and preventive care, programmes that turn goals into strategies (e.g. strengthening the healthcare system), and schemes giving concrete services (Ayushman Bharat PM-JAY, health and wellness centres, Janani Suraksha Yojana, Mission Indradhanush). |
| `chk_ss9b4_sh_roles` | 9 ss2 ch4 | core | States that policy needs the combined efforts of many: citizens (identify problems, vote, suggest, give feedback), elected representatives (represent people, raise issues, make laws, approve budgets) and officials and departments (prepare, implement, coordinate and monitor policies and services). |
| `chk_ss9b4_co_levels` | 9 ss2 ch4 | core | States that policies in a vast, diverse country need multi-level planning and that success depends on coordination among stakeholders, as in Khelo Bharat Niti 2025: the Union provides framework and funding, states build ecosystems and attract private investment, districts and blocks run programmes, and private organisations sponsor and invest. |
| `chk_ss9b5_pf_pillars` | 9 ss2 ch5 | core | Names the five pillars (income, budgeting, saving, investing, protection and risk management), explains income as money received for products sold or services rendered and as the starting point, and gives the purpose of each other pillar. |
| `chk_ss9b5_bg_steps` | 9 ss2 ch5 | core | Gives the four steps in budgeting: identify expenses, set a savings goal (e.g. ₹3,000 in six months means ₹500 a month), track actual spending against the budget, and review and adjust it when income, expenses or goals change. |
| `chk_ss9b5_sv_saving` | 9 ss2 ch5 | supporting | Defines saving as keeping aside part of income for future use (a financial surplus built up over time) and explains why it matters: comfortable living, emergencies and funds for future investments. |
| `chk_ss9b5_rr_factors` | 9 ss2 ch5 | core | Names and defines the four factors for an investment decision: risk (chance of losing money), return (profit earned), time horizon (how long money can stay invested) and liquidity (how easily an asset converts to cash). |
| `chk_ss9b6_ea_lijjat` | 9 ss2 ch6 | core | Describes Lijjat Papad: seven homemakers started in 1959 with borrowed equipment, a recipe and ₹80 and relied on grit and unity, formed a cooperative where every member is an equal owner and profits are shared equally, and grew to over 45,000 women members while making women financially independent. |
| `chk_ss9b6_bp_market` | 9 ss2 ch6 | core | Describes the first planning considerations: understanding customer needs (what people want), identifying potential customers to decide what to offer, and planning finances by estimating the initial investment (equipment, rent, salaries, ingredients, packaging) and how to arrange funds. |
| `chk_ss9b6_fa_roles` | 9 ss2 ch6 | core | Explains the roles: management plans, organises and guides resources to achieve goals while operations produces and delivers goods or services efficiently and on time; human resources are the people employed who contribute to the business; marketing and sales attract customers and convince them to buy. |
| `chk_ss9b6_ch_traits` | 9 ss2 ch6 | core | Lists the Chettiar strengths (strong business ethics and trust-based lending, excellent accounting and record-keeping, reinvesting profits into trade, temples, education and community welfare) and the lesson that risk-taking, discipline and long-term vision build sustainable businesses. |
| `chk_ss9a1_kt_change` | 9 ss ch1 | supporting | States that society has changed greatly over thousands of years: early communities depended on nature, then learnt to grow crops, domesticate animals, build settlements, develop tools, exchange goods and organise governance. |
| `chk_ss9a1_kt_traditions` | 9 ss ch1 | core | Describes India's knowledge traditions: early thinkers valued questioning and reasoning, the Pañchamahābhūtas sees nature as interconnected, vasudhaiva kuṭumbakam expresses the world as one family, and the Arthaśhāstra examined administration, economy, taxation and rulers' duties. |
| `chk_ss9a1_gh_sources` | 9 ss ch1 | core | Distinguishes types of historical sources: literary (travelogues, memoirs, folklore, revenue documents), archaeological (monuments, artefacts, sculptures), epigraphic (inscriptions on stone or metal) and numismatic (coins and currency). |
| `chk_ss9a2_pb_cause` | 9 ss ch2 | core | States that tectonic plates are moved by convection currents in the mantle: heat from the core makes molten material rise while cooler material sinks, pushing and pulling the plates. |
| `chk_ss9a2_er_impact` | 9 ss ch2 | core | States how erosion affects livelihoods: it strips fertile topsoil (lower crop yields), washes away land, houses and roads near rivers and coasts, destabilises land for construction and mining, and damages tourism and fishing. |
| `chk_ss9a2_ag_river` | 9 ss ch2 | core | Describes river landforms by course: V-shaped valleys, waterfalls and rapids in the upper course; meanders, oxbow lakes and floodplains in the middle; deltas, levees and alluvial fans in the lower course. |
| `chk_ss9a2_al_coast` | 9 ss ch2 | core | Describes coastal landforms: beaches made by wave deposition, and by erosion cliffs, wave-cut platforms, caves, arches (caves meeting through a headland) and stacks (pillars left after arches collapse). |
| `chk_ss9a2_la_avalanche` | 9 ss ch2 | core | States that avalanches are caused by sudden instability of snow on steep slopes: heavy snowfall adds weight, a sudden temperature rise reduces friction, winds pile snow unevenly, and earthquakes or activities like skiing and construction can trigger them. |
| `chk_ss9a3_at_comp` | 9 ss ch3 | core | States that the atmosphere is a mixture of gases, mainly nitrogen and oxygen, with smaller amounts of carbon dioxide, argon and others, plus water vapour and dust. |
| `chk_ss9a3_wc_elements` | 9 ss ch3 | core | Names the elements of weather and climate (temperature, precipitation, humidity, wind, pressure) and explains that insolation, and so temperature, falls from the equator to the poles, humidity is water vapour in the air (higher when warm) and precipitation occurs when saturated air condenses and falls. |
| `chk_ss9a3_sn_imd` | 9 ss ch3 | core | States that India's climate is tropical monsoon and the IMD recognises four seasons: winter, summer or pre-monsoon, monsoon or rainy, and post-monsoon (retreating monsoon), with the Himalayan states having two extra seasons. |
| `chk_ss9a3_mo_sw` | 9 ss ch3 | core | Explains that the south-west (summer) monsoon is a seasonal reversal of wind caused by unequal heating: land heats faster than the sea, creating low pressure over India so moist winds blow from the ocean to the land, bringing most of the rainfall between June and September. |
| `chk_ss9a3_cc_effect` | 9 ss ch3 | core | States the effects of climate change: more frequent floods and droughts, melting glaciers, rising sea levels and biodiversity loss, threatening ecosystems, health, agriculture and livelihoods, including women and children. |
| `chk_ss9a3_pj_effects` | 9 ss ch3 | supporting | States the effects of the Punjab floods: loss of life, people moved to relief camps, farmland and paddy damaged, poultry and dairy farms destroyed, roads and bridges damaged, and waterborne disease from standing water. |
| `chk_ss9a4_mp_sumer` | 9 ss ch4 | core | Describes the Sumerians as the first city-based civilisation: they built dams and canals and used mud and burnt bricks, built a ziggurat for each city's chief god with economic life tied to the temple, and invented cuneiform writing around 3200 BCE. |
| `chk_ss9a5_as_three` | 9 ss ch5 | core | Names and distinguishes the three Vedic assemblies: the sabhā (smaller, elite, judicial), the samiti (larger, representing the broader population, policy and political affairs) and the vidhata (popular gathering of the janas, discussing warfare and politics). |
| `chk_ss9a5_kg_ideals` | 9 ss ch5 | core | States ideals of kingship from early texts: the Arthaśhāstra (an active king inspires active officers), the Yajurveda coronation oath (judge impartially, protect from calamities, do good to the people) and the Mahābhārata's Śhānti Parva (ethical conduct, justice, responsibility to subjects). |
| `chk_ss9a5_vj_mobility` | 9 ss ch5 | supporting | States that varṇa and jāti were not always rigid and there was considerable mobility: rulers came from diverse backgrounds, a guild of silk weavers migrated from Lata to Dashapura (Mandsaur inscription) and brāhmaṇas appear as land managers (Karitalai plates). |
| `chk_ss9a6_dt_roots` | 9 ss ch6 | core | States that democratic ideas are old in India: Vedic assemblies and republican gaṇas involved collective decision-making, the Aikyamatya Sūktam stresses shared discussion, and the Bauddha Saṁghas allowed debate, choosing leaders and voting. |
| `chk_ss9a6_ch_emergency` | 9 ss ch6 | core | Describes the Emergency of 1975–77: Fundamental Rights were suspended, the press censored and leaders arrested; Jayaprakash Narayan's movements mobilised citizens, and after it was lifted in 1977 the ruling government was defeated, showing democracy's strength and resilience. |
| `chk_ss9a7_rp_corrupt` | 9 ss ch7 | supporting | Gives examples of corrupt practices under the 1951 Act: gifts or promises to influence contesting or voting, appeals to vote on grounds of religion, caste, race, community or language, and taking help from government personnel. |
| `chk_ss9a7_ec_functions` | 9 ss ch7 | core | Describes ECI functions: preparing and revising electoral rolls (enumerators, Special Intensive Revision so no eligible citizen is left out and no ineligible person included), fixing election schedules considering weather, farming and festivals, registering parties, allotting symbols and settling disputes quasi-judicially. |
| `chk_ss9a8_pm_planned` | 9 ss ch8 | core | Describes a planned economy: a central planning authority makes all major decisions and owns most resources, enterprises follow its targets, competition is restricted and there is little motivation to improve quality or innovate (e.g. the former Soviet Union, North Korea, Cuba). |
| `chk_ss9a8_pm_market` | 9 ss ch8 | core | Describes a market economy: demand and supply decide what, how and how much to produce with little government intervention (the government acts as a referee for safety and law and order), private ownership dominates, and competition encourages quality, lower prices and innovation (e.g. USA, Japan, Hong Kong). |
| `chk_ss9a9_dd_other` | 9 ss ch9 | core | Explains other determinants of demand: rising income, tastes and preferences, population size and composition, seasonality, and future price expectations, and that diminishing marginal utility lowers willingness to pay for more units. |
| `chk_ss9a9_dy_moving` | 9 ss ch9 | core | States that in theory equilibrium is where demand and supply intersect, but real markets are dynamic: technology, wages, interest rates, wars, pandemics, weather and disasters keep changing demand and supply, so equilibrium is never stable and the market is always adjusting to a new one. |
| `chk_ss9a9_dy_examples` | 9 ss ch9 | supporting | Gives examples of dynamic markets: face-mask demand surged in 2020 while supply lagged so prices rose, then suppliers adjusted and prices fell; hotel tariffs change with demand, season and special situations. |
| `chk_ss9a9_gv_regulation` | 9 ss ch9 | core | States that governments regulate unfair practices: price ceilings (maximum prices for essentials like medicines), price floors (a minimum wage) and controls on monopolies that raise prices, lower quality and restrict supply. |

## Reworded on 1 January 2027

The checks above that read like a list were mostly left as they were. Students talking naturally name two or three things, and answers
written that way failed on them, so 91 core checks were reworded: the idea stays required, the list became examples ("such as"), and side
details (dates, second examples) were dropped. Lists whose order or completeness is the point (the eight planets, levels of
classification, budgeting steps, lens images) stay whole. Measurements: last section of [MODEL_REPORT.md](MODEL_REPORT.md).

| Check | Class | Now |
|---|---|---|
| `chk_ch5_mixed_record` | 10 | Describes the mixed record: success in things such as regular and free elections and open debate, but shortfalls in things such as fair chances for everyone, public debate on every decision, or sharing information. |
| `chk_eco2_farmer_support` | 10 | Mentions the support small and marginal farmers need, such as timely seeds, inputs, credit, storage or marketing. |
| `chk_eco4_consumers_benefit` | 10 | States that greater competition has benefited consumers, especially the well-off in urban areas, for example with more choice, better quality or lower prices. |
| `chk_geo1_black_where` | 10 | States that black soil is typical of the Deccan trap (basalt) region, made of lava flows, in states such as Maharashtra, Madhya Pradesh and Chhattisgarh. |
| `chk_geo1_land_importance` | 10 | States that land is a very important natural resource that supports things such as vegetation, wildlife, human life, economic activities and transport. |
| `chk_geo1_laterite_properties` | 10 | Describes laterite soil as acidic and poor in plant nutrients, found in places such as the southern states, the Western Ghats region, Odisha or the North-east. |
| `chk_geo1_nsa_varies` | 10 | States that net sown area varies greatly between states: over 80 per cent in states such as Punjab and Haryana, but under 10 per cent in places such as Arunachal Pradesh, Mizoram or Manipur. |
| `chk_geo5_cu_uses` | 10 | States that copper, being a good conductor that is easily shaped (malleable and ductile), is used in things such as electrical cables, electronics and chemical industries. |
| `chk_geo6_air_effects` | 10 | States that air pollution harms living things such as people, animals and plants, and also things such as buildings or the atmosphere as a whole. |
| `chk_geo6_chem_organic` | 10 | States that organic chemicals include petrochemicals, used to make things such as synthetic fibres, synthetic rubber, plastics, dyes or medicines. |
| `chk_geo6_cot_location` | 10 | Names factors that localised it, such as availability of raw cotton, market, transport including ports, labour or moist climate. |
| `chk_geo6_ctrl_air` | 10 | Names steps to reduce air pollution, such as fitting smoke stacks with precipitators, filters or scrubbers, or using oil or gas instead of coal. |
| `chk_geo7_air_northeast` | 10 | States that air travel has made access easier in the north-east, where the land is difficult to cross, with things such as big rivers, hills, dense forests, frequent floods or international borders. |
| `chk_geo7_mass_media` | 10 | Names media of mass communication, such as radio, television, newspapers, magazines, books or films. |
| `chk_hist2_nc_stages` | 10 | States that the movement was to begin with surrender of titles and a boycott of things such as government services, courts, councils, schools and foreign goods. |
| `chk_hist2_women_role` | 10 | States that women took part on a large scale, for example by joining protest marches, making salt, picketing foreign cloth and liquor shops or going to jail. |
| `chk_hist3_dep_when` | 10 | States that the Great Depression began around 1929 and lasted till the mid-1930s, with a very large fall in things such as production, employment, incomes or trade. |
| `chk_hist3_end_debt` | 10 | States that from the mid-1970s developing countries were forced to borrow from Western commercial banks and private lenders, which led to debt crises and to lower incomes or more poverty, in places such as Africa and Latin America. |
| `chk_hist3_glob_carried` | 10 | States that they carried not only goods but also things such as money, values, skills, ideas, inventions or even germs and diseases. |
| `chk_hist3_indent_agents` | 10 | States that agents paid a small commission tempted migrants with false information about things such as where they were going, the travel, the work or the living conditions, and sometimes took away the unwilling by force. |
| `chk_hist3_war_industrial` | 10 | States that the First World War was the first modern industrial war, using weapons such as machine guns, tanks, aircraft or chemical weapons on a massive scale. |
| `chk_hist4_pec_agencies` | 10 | States that European Managing Agencies focused on products needed mainly for export rather than for sale in India, such as tea, coffee, mining, indigo or jute. |
| `chk_hist5_ms_tradition` | 10 | States that India had a very rich and old tradition of handwritten manuscripts in languages such as Sanskrit, Arabic, Persian or vernacular languages, copied on palm leaves or handmade paper. |
| `chk_sci10c4_fg_hetero` | 10 | States that one or more hydrogens of a hydrocarbon chain can be replaced by another element such as a halogen, oxygen, nitrogen or sulphur, and the replacing element is called a heteroatom. |
| `chk_sci10c4_tv_valency` | 10 | States that carbon has a valency of four so it can bond with four other atoms, including atoms of other elements such as oxygen, hydrogen, nitrogen, sulphur or chlorine. |
| `chk_sci10c5_hs_parasite` | 10 | States that parasites get their nutrition from plants or animals without killing them, for example cuscuta (amar-bel), ticks, lice, leeches or tape-worms. |
| `chk_g6s12_comet_def` | 6 | States that comets are objects with long tails, made of things such as dust, gases, rocks and ice. |
| `chk_g6s2_habitat_provides` | 6 | States that the habitat provides what living things need, such as food, water, air or shelter. |
| `chk_g6s3_fats` | 6 | States that fat is a source of stored energy and is found in foods such as ghee, oils, nuts or seeds. |
| `chk_g6s3_millets` | 6 | States that grains such as jowar, bajra, ragi or sanwa are millets, nutritious grains native to India that grow in different climates. |
| `chk_g6s3_needs_vary` | 6 | States that nutritional requirements vary with things such as age, gender, physical activity, health or lifestyle. |
| `chk_g7ch14_t5c1_3_2` | 7 | States that Dhivehi borrows words from Indian languages such as Sanskrit, Prakrit, Tamil, Malayalam or Hindi. |
| `chk_g7ch16_t1c2_2_2` | 7 | States that he learned Sanskrit and wrote a very wide survey of India, covering subjects such as religion, philosophy, literature, geography or sciences. |
| `chk_g7ch16_t3c1_3_2` | 7 | States that he wrote Samarāṅgaṇa Sūtradhāra, on subjects such as architecture, town planning, temple construction, sculpture or mechanical devices. |
| `chk_g7ch19_t2c2_3_1` | 7 | States that communication infrastructure includes things such as cables, wireless devices, towers, satellites or data centres. |
| `chk_g7ch19_t3c1_1_1` | 7 | States that places such as schools, colleges, hospitals, police stations, courts, parks or libraries are known as social infrastructure. |
| `chk_g7ch6_chera_trade` | 7 | States that the Cheras traded with the Roman Empire and West Asia, exporting goods such as spices, timber, ivory or pearls. |
| `chk_g7ch7_strategies` | 7 | States that Gupta rulers used not only military conquest but also means such as diplomacy and alliances, including marriages, to expand and strengthen their empire. |
| `chk_g7s2_t1c2_2_1` | 7 | Says that bases (basic substances) feel slippery and taste bitter. |
| `chk_g8c2_t2c2_1_1` | 8 | Says that Aurangzeb's many wars used up the treasury. |
| `chk_sci9c10_rv_control` | 9 | States that soft, porous surfaces such as sound absorbing panels, cushioned chairs or curtains reduce unwanted reverberation, which could otherwise lead to a garbled sound. |
| `chk_sci9c11_sm_sti` | 9 | States that sexually transmitted infections include ones such as gonorrhoea, herpes, syphilis, genital warts or HIV, and that using condoms can help prevent them. |
| `chk_sci9c1_lang_symbols` | 9 | Gives examples of quantities with their symbols, such as mass m, velocity v, force F or electric current I, each with a defined unit. |
| `chk_sci9c1_sci_how` | 9 | States that science is not only about what we know but also how we know it, through things such as observations, measurements, models and ideas that are tested and then revised or discarded. |
| `chk_sci9c2_div_uses` | 9 | States that mitosis is important for things such as growth, repair and asexual reproduction, while meiosis is important for sexual reproduction and genetic diversity. |
| `chk_sci9c2_lyso_role` | 9 | States that lysosomes are sacs filled with enzymes that break down unwanted material, such as proteins, carbohydrates, fats or damaged parts, keeping the cell clean and healthy. |
| `chk_sci9c3_ms_parts` | 9 | States that the musculoskeletal system is made of parts such as bones, muscles, joints and tendons, and helps us stand, move and protect organs. |
| `chk_ss9a1_di_four_3` | 9 | Says that one of the core disciplines is Political Science, which studies things such as governance, power, rights and responsibilities. |
| `chk_ss9a1_dl_chance` | 9 | States that society does not function by chance but is shaped by factors such as history, geography, institutions, resources or human choices, which Social Science explores through evidence and reasoning. |
| `chk_ss9a1_fs_change` | 9 | States that rapid change from things such as new technologies, growing cities, environmental concerns, migration or global connections makes Social Science more important. |
| `chk_ss9a1_gh_geo` | 9 | States that Geography studies where places, objects and people are and why, and how people and the environment affect each other, using tools such as maps, globes, atlases or GIS. |
| `chk_ss9a1_kt_methods` | 9 | States that social scientists use methods such as observing, interviewing, surveys, examining documents or comparing times and places, drawing on multiple sources to build explanations based on evidence. |
| `chk_ss9a1_pe_econ` | 9 | States that Economics studies how people and societies use limited resources to meet needs, including how goods and services are produced, exchanged and distributed. |
| `chk_ss9a1_wy_diversity` | 9 | States that Social Science explains differences in things such as languages, customs or occupations as outcomes of factors such as geography, history, culture or the economy, which builds respect and cooperation. |
| `chk_ss9a2_al_coast` | 9 | Describes coastal landforms: beaches made by wave deposition, and ones made by erosion, such as cliffs, wave-cut platforms, caves, arches or stacks. |
| `chk_ss9a2_er_def` | 9 | Defines erosion as the wearing away and carrying of soil and rock by agents such as water, wind, ice or waves. |
| `chk_ss9a2_er_impact` | 9 | States how erosion affects people's lives, for example by stripping fertile topsoil so crops are poorer, washing away land, houses and roads, making land unsafe to build on, or damaging tourism and fishing. |
| `chk_ss9a2_gd_glof` | 9 | States that GLOFs result when melting glaciers raise glacial lake levels and the natural ice or moraine dam collapses, set off by something such as heavy rain, an earthquake, an avalanche or a landslide, flooding the areas downstream. |
| `chk_ss9a2_rf_surface` | 9 | States that plate movement forms features of the Earth's surface such as mountains, valleys, ocean basins, volcanoes or earthquakes, and explains where continents and oceans are. |
| `chk_ss9a3_at_comp` | 9 | States that the atmosphere is a mixture of gases, mainly nitrogen and oxygen, with smaller amounts of others such as carbon dioxide, argon or water vapour. |
| `chk_ss9a3_cc_effect` | 9 | States effects of climate change, such as more frequent floods and droughts, melting glaciers, rising sea levels or loss of biodiversity, which threaten living things and people's lives, such as health, farming or livelihoods. |
| `chk_ss9a3_mm_agri` | 9 | States that most of India's agriculture depends on monsoon rain, so a good monsoon ensures food and water supply, and that the monsoon also affects things such as daily life, transport, festivals or rural jobs. |
| `chk_ss9a3_wc_elements` | 9 | Names elements of weather and climate, such as temperature, precipitation, humidity, wind or pressure, and explains that temperature falls from the equator to the poles. |
| `chk_ss9a4_eh_crafts` | 9 | States that Early Harappan sites show crafts such as pottery, beads, shell bangles, terracotta or copper working, and that things such as perimeter walls, seals or the script probably began in this stage. |
| `chk_ss9a4_mg_village` | 9 | States that Mehrgarh is the oldest Neolithic site and earliest agricultural village (about 7000 BCE), whose people did things such as build brick houses, grow wheat and barley, or raise sheep, goats and cattle. |
| `chk_ss9a6_ac_account` | 9 | States that democratic governments are accountable to citizens, who judge them through means such as elections, debates or civil society, and that the RTI Act lets citizens seek information from government agencies. |
| `chk_ss9a6_dt_def` | 9 | Defines democracy as government in which power rests with citizens, who elect representatives through free and fair elections, founded on values such as freedom, equality, justice, rights and duties. |
| `chk_ss9a7_al_challenges` | 9 | States that running elections for such a huge number of voters is challenging, with problems such as misinformation, fake news or intimidation, which the Election Commission addresses through means such as the Model Code of Conduct, EVMs, VVPAT or awareness campaigns. |
| `chk_ss9a7_ec_functions` | 9 | Describes functions of the Election Commission, such as preparing and revising electoral rolls, fixing election schedules, registering parties, allotting symbols or settling disputes. |
| `chk_ss9a7_pp_role` | 9 | States that most candidates belong to parties, and that parties help voters in ways such as telling them about candidates and issues, organising opinion, campaigning or offering choices, so they can decide with information. |
| `chk_ss9a8_pm_market` | 9 | Describes a market economy: demand and supply decide what, how and how much to produce with little government intervention, private ownership dominates, and competition brings benefits such as better quality, lower prices or innovation. |
| `chk_ss9a8_wp_whom` | 9 | States that 'for whom to produce' means deciding which group of consumers to serve, according to things such as their needs, income, tastes or demand. |
| `chk_ss9a9_dd_other` | 9 | Explains other things that change demand besides price, such as rising income, tastes and preferences, population, season, or expected future prices. |
| `chk_ss9a9_dy_moving` | 9 | States that in theory equilibrium is where demand and supply meet, but real markets keep changing because of things such as technology, wages, wars, pandemics, weather or disasters, so equilibrium is never stable. |
| `chk_ss9b1_mr_kinds` | 9 | Defines marine resources as useful or valuable things of the ocean, classified into living and non-living resources, such as fish, coral reefs, oil and gas, minerals, sand, or tidal and wave energy. |
| `chk_ss9b1_mr_signif` | 9 | States that marine resources are vital to people for things such as food, livelihoods (fishing, trade, tourism), energy or materials, but must be used responsibly without harming the ocean. |
| `chk_ss9b1_mrule_what` | 9 | States that international maritime law keeps the sea safe, fair and peaceful by doing things such as regulating ships, protecting the marine environment, safeguarding trade routes or settling disputes. |
| `chk_ss9b1_or_features` | 9 | Describes key features of the ocean floor, such as seamounts, trenches (deepest parts), the volcanic Mid-Ocean Ridge, the flat abyssal plain, the shallow continental shelf or the steep continental slope. |
| `chk_ss9b1_wv_coast` | 9 | States that waves shape the coast: by erosion they form features such as sea caves, arches, stacks or stumps, and by deposition they form beaches. |
| `chk_ss9b2_dt_desert` | 9 | States that deserts are the driest biomes, hot or cold, with little vegetation, where living things such as cacti, camels, lizards or snakes survive by storing water or withstanding heat and dryness. |
| `chk_ss9b2_fc_challenges` | 9 | States the challenges of forest dwellers, such as poor access to healthcare, education or clean water, limits on taking forest produce, lack of a steady income, natural disasters, or crop damage by wild animals. |
| `chk_ss9b2_fg_forest` | 9 | States that tropical rainforests lie near the Equator, are hot and wet all year, and have dense forests with a very rich variety of life. |
| `chk_ss9b2_fl_livelihood` | 9 | States that tribal and rural communities depend on forests for daily needs such as food, fuel, fodder, medicine or timber, and for forest products they use or sell, such as honey, fruits or resins. |
| `chk_ss9b2_ml_practice` | 9 | States that Mendha Lekha protects its forest in ways such as regulating tree cutting, preventing fires and harvesting bamboo carefully, and uses the income for the village, such as for education or infrastructure. |
| `chk_ss9b3_ah_victories` | 9 | States that the Ahoms kept their independence from the Mughals, with Lachit Borphukan defeating the Mughal fleet at Saraighat, and that they endured through means such as alliances, guerrilla tactics, geography, the Paik system or river boats. |
| `chk_ss9b3_bk_features` | 9 | States that Bhakti was personal devotion expressed in hymns in local languages, spreading from the south of India to the north, and stressing values such as equality, inclusivity or simplicity. |
| `chk_ss9b3_tr_merchants` | 9 | States that powerful merchant groups controlled wealth and trade, funded states and acted in roles such as traders, bankers, brokers, interpreters or diplomats, and that the strong economy helped people to resist. |
| `chk_ss9b3_vj_peak` | 9 | States that Vijayanagara grew rich and encouraged literature in languages such as Kannada, Telugu, Tamil and Sanskrit, was at its peak under Kṛiṣhṇadevarāya, and was defeated at Talikota by an alliance of the Deccan sultanates. |
| `chk_ss9b4_gg_features` | 9 | States that good governance needs everyone to do their part, not only the government but also groups such as citizens, the media, civil society and the private sector, and that it has features such as transparency, accountability, participation, the rule of law or inclusiveness. |
| `chk_ss9b4_gv_def` | 9 | States that democratic governance puts citizens at the centre, rests on principles such as transparency, accountability, participation and the rule of law, and is the process by which institutions and citizens work together to decide and act. |
| `chk_ss9b4_pp_def` | 9 | Defines public policy as a course of action adopted by the government to solve public problems, meet people's needs or promote welfare. |

## Shortened on 2 January 2027

290 core checks, nearly all Class 9 and 10, asked for the idea and its side facts in one long sentence (dates, place names, second
examples, article numbers): 36 words on average, now 23. A student who gave the idea but not every side fact failed. The idea and its
reason stay required; side facts became examples ("such as") or went. Checks where the detail is the idea were left alone (laws, image
positions, the sides of the heart). Six more were shortened and
put back, because a short answer without the idea was then given the point: `chk_ss9a8_hp_factors`, `chk_ss9b5_bg_purpose`, `chk_ss9b2_bd_conserve`, `chk_hist4_manc_civil`, `chk_ss9a4_mp_sumer`, `chk_ss9a6_ch_emergency`. The old wording is in git. Measurements: last section of [MODEL_REPORT.md](MODEL_REPORT.md).

| Check | Class | Now |
|---|---|---|
| `chk_ch3_communal_politics_def` | 10 | Explains communal politics as using religion in politics in a one-sided way, for example treating one religion as superior, setting it against another, or using state power to dominate. |
| `chk_eco3_poor_informal` | 10 | States that poor households depend mostly on informal sources while rich households get most of their credit from cheap formal sources. |
| `chk_eco5_mandatory_products` | 10 | Explains that certification is mandatory for products that affect health and safety or are used by many people, such as LPG cylinders or food colours, though not for all products. |
| `chk_geo1_rio_summit` | 10 | Describes the Rio de Janeiro Earth Summit of 1992, where world leaders agreed on protecting the environment, for example through declarations on climate change and biodiversity or Agenda 21. |
| `chk_geo3_sediment` | 10 | Explains that damming affects a river's natural flow, so sediment collects at the bottom of the reservoir, which harms aquatic life. |
| `chk_hist2_bm_symbol` | 10 | States that a nation's identity is often symbolised by a figure or image that helps people identify with it, and India came to be seen as Bharat Mata. |
| `chk_hist3_glob_long` | 10 | States that the making of the global world has a long history, of things such as trade, migration or the movement of capital, and is not only recent. |
| `chk_hist3_rec_britain` | 10 | States that Britain faced a prolonged crisis after the war because industries had grown in places such as India and Japan, and it could not win back its dominance in the Indian market. |
| `chk_hist3_rec_boom` | 10 | States that when the war boom ended, production fell and there were huge job losses. |
| `chk_hist3_dep_loans` | 10 | States that many countries depended on US loans, and when US lenders panicked and the loans dried up, those countries fell into an acute crisis. |
| `chk_hist3_early_growth` | 10 | States that the Bretton Woods system brought unprecedented growth of trade and incomes to Western industrial nations and Japan. |
| `chk_hist3_end_dollar` | 10 | States that the dollar could no longer keep its value in relation to gold, so fixed exchange rates collapsed and floating exchange rates began. |
| `chk_hist4_hand_designs` | 10 | States that machines made standard goods for a mass market, but there was demand for intricate designs and special shapes that needed human skill. |
| `chk_hist4_gom_monopoly` | 10 | States that once the Company had political power it claimed a monopoly right to trade and removed its competitors. |
| `chk_hist4_gom_gomastha` | 10 | States that the Company appointed a paid servant, the gomastha, to supervise weavers, collect supplies or check the quality of cloth. |
| `chk_hist4_ent_china` | 10 | States that many Indian business groups made their money in the China trade and some then invested it in industry. |
| `chk_hist4_ent_squeeze` | 10 | States that as colonial control tightened, Indian merchants were shut out of much trade, for example exporting manufactured goods or shipping. |
| `chk_hist4_small_flyshuttle` | 10 | States that weavers took up looms with a fly shuttle, which let each worker produce more and faster. |
| `chk_hist5_china_urban` | 10 | States that as urban culture grew in China print was used for more than learning, for example for trade information, leisure reading or writing by women. |
| `chk_hist5_eur_limits` | 10 | States that handwritten manuscripts could not meet the growing demand because copying was expensive and slow, and manuscripts were fragile or hard to carry. |
| `chk_hist5_eur_need` | 10 | States that there was a great need for a quicker and cheaper way to reproduce texts than woodblocks. |
| `chk_hist5_diss_index` | 10 | States that the Roman Church, troubled by people questioning the faith, put controls on publishers and booksellers and kept an Index of Prohibited Books. |
| `chk_hist5_mania_ideas` | 10 | States that print made the ideas of scientists and philosophers, such as Newton, Voltaire or Rousseau, reach ordinary readers. |
| `chk_hist5_fr_reason` | 10 | States that Enlightenment thinkers argued for reason rather than custom and attacked the authority of the Church or the despotic power of the state. |
| `chk_hist5_fr_debate` | 10 | States that print created a new culture of dialogue and debate in which people questioned old values, norms and institutions. |
| `chk_hist5_nin_women` | 10 | States that women became important as readers and writers, for example through magazines and manuals meant for them or women novelists. |
| `chk_hist5_rr_debates` | 10 | States that religious debates were carried out in public and in print, so that a wider public could take part. |
| `chk_hist5_rr_ulama` | 10 | States that the ulama, worried about colonial rule, used cheap lithographic presses to publish translations of scriptures and religious newspapers or tracts. |
| `chk_hist5_nf_novel` | 10 | States that as more people could read they wanted to see their own lives and emotions reflected, and the novel gave them this. |
| `chk_hist5_nf_visual` | 10 | States that printing let pictures be made in many copies, such as Raja Ravi Varma's images, cheap prints or calendars that even the poor could buy. |
| `chk_hist5_wp_reading` | 10 | States that women's reading increased greatly in middle-class homes, and that some families educated them at home or sent them to school. |
| `chk_hist5_poor_caste` | 10 | States that caste discrimination was written about in printed tracts and essays, by writers such as Jyotiba Phule, Ambedkar or Periyar. |
| `chk_hist5_cens_powers` | 10 | States that the Vernacular Press Act gave the government the right to censor newspapers, and papers that ignored a warning could have their press seized. |
| `chk_hist5_cens_gandhi` | 10 | States that Gandhi said the fight for Swaraj meant a fight for freedoms such as liberty of speech, of the press or of association, which the government wanted to crush. |
| `chk_sci10c10_rb_drops` | 10 | States that a rainbow is a natural spectrum caused by tiny water droplets acting like prisms, splitting sunlight into its colours. |
| `chk_sci10c11_am_units` | 10 | States that current is the charge flowing per second (I = Q/t) and is measured in amperes, with charge in coulombs. |
| `chk_sci10c11_rs_def` | 10 | States that resistance is the property of a conductor to resist the flow of charge, and its SI unit is the ohm. |
| `chk_sci10c11_rv_property` | 10 | States that resistivity is a characteristic property of a material, low for metals and high for insulators. |
| `chk_sci10c11_rv_uses` | 10 | Gives uses that follow from resistivity, such as alloys in heaters, tungsten in bulb filaments, or copper and aluminium in transmission lines. |
| `chk_sci10c11_ap_bulb` | 10 | States that a bulb filament must get very hot without melting, so it is made of high-melting-point tungsten. |
| `chk_sci10c11_pe_energy` | 10 | States that electrical energy is power × time and that its commercial unit is the kilowatt hour (a 'unit'). |
| `chk_sci10c12_dw_wires` | 10 | States that the mains has a live wire and a neutral wire, and that appliances are connected across them in parallel so each gets the same potential difference. |
| `chk_sci10c12_dw_earth` | 10 | States that the earth wire connects the metallic body of appliances to the earth, so leakage current flows away and the user does not get a severe shock. |
| `chk_sci10c12_ov_causes` | 10 | States that short-circuiting occurs when the live and neutral wires touch, making the current rise abruptly, and that too many appliances on one socket can also cause overloading. |
| `chk_sci10c13_es_def` | 10 | Defines an ecosystem as all the interacting organisms in an area together with the non-living things, such as temperature, rainfall, wind, soil or minerals. |
| `chk_sci10c13_ef_loss` | 10 | States that energy is lost at each step of a food chain, much of it as heat, so less passes on to the next level. |
| `chk_sci10c13_oz_depletion` | 10 | States that ozone fell sharply because of CFCs, and that countries agreed to limit their production. |
| `chk_sci10c2_dl_rule` | 10 | States that acid must be added slowly to water, not water to acid, because the mixture could splash out and cause burns or break the container. |
| `chk_sci10c2_sw_depends` | 10 | States that the strength of acids and bases depends on the number of H+ ions and OH- ions they produce. |
| `chk_sci10c3_al_iron` | 10 | States that pure iron is soft, so it is mixed with other elements, such as a little carbon to make it hard, or nickel and chromium to make stainless steel. |
| `chk_sci10c4_hs_def` | 10 | Defines a homologous series as a series of compounds with the same functional group on carbon chains of different lengths, with very similar chemical properties. |
| `chk_sci10c4_hw_detergent` | 10 | States that detergents do not form insoluble precipitates with calcium and magnesium ions, so they stay effective in hard water. |
| `chk_sci10c5_st_soil` | 10 | States that land plants take up water and materials such as nitrogen, phosphorus, iron or magnesium from the soil through their roots. |
| `chk_sci10c5_hc_double` | 10 | States that in many vertebrates blood passes through the heart twice in each cycle, called double circulation, unlike fishes, where it passes once. |
| `chk_sci10c5_tw_day_night` | 10 | States that root pressure is more important at night while transpiration pull is the major driving force by day. |
| `chk_sci10c5_tr_energy` | 10 | States that translocation uses energy: sucrose is moved into the phloem using ATP, water follows, and the pressure moves the food to tissues that need it. |
| `chk_sci10c5_np_reabsorb` | 10 | States that useful substances such as glucose, amino acids, salts and much of the water are re-absorbed from the filtrate as it flows along the tube. |
| `chk_sci10c5_ak_work` | 10 | States that in dialysis blood passes through tubes with a semi-permeable lining in a dialysing fluid, wastes diffuse into the fluid, and the cleaned blood is pumped back. |
| `chk_sci10c5_pe_store` | 10 | States that plants store waste products in places such as vacuoles, leaves that fall off, or gums and resins in old xylem. |
| `chk_sci10c6_bp_forebrain` | 10 | States that the fore-brain is the main thinking part, which receives sensory impulses, interprets them and controls voluntary muscles. |
| `chk_sci10c7_dc_variation` | 10 | States that DNA copying is not absolutely reliable, so the copies are similar but may not be identical. |
| `chk_sci10c7_pf_seed` | 10 | States that after fertilisation the zygote becomes an embryo, the ovule becomes a seed and the ovary ripens into a fruit. |
| `chk_sci10c7_pu_changes` | 10 | States changes at puberty, including ones common to boys and girls, such as new hair or pimples, and ones that differ, such as menstruation in girls or a cracking voice in boys. |
| `chk_sci10c7_ma_delivery` | 10 | States that sperms travel through the vas deferens to the urethra, and that glands such as the prostate and seminal vesicles add a fluid that helps them. |
| `chk_sci10c7_fe_placenta` | 10 | States that the placenta passes glucose and oxygen from the mother's blood to the embryo and wastes from the embryo to the mother's blood. |
| `chk_sci10c7_rh_sti` | 10 | States that many diseases, such as gonorrhoea, syphilis, warts or HIV-AIDS, are sexually transmitted, and that a condom helps prevent them to some extent. |
| `chk_sci10c8_sd_strategies` | 10 | States that in some species sex is not decided by genes, for example by incubation temperature in some reptiles, or in snails, which can change sex. |
| `chk_g7ch2_temp_precip` | 7 | States that temperature is how hot or cold the atmosphere is and that precipitation is water falling from the sky, such as rain or snow. |
| `chk_sci9c10_pi_infra_ultra` | 9 | Defines infrasonic waves (below 20 Hz) and ultrasonic waves (above 20 kHz), which humans cannot hear. |
| `chk_sci9c10_ap_infra` | 9 | States that infrasonic waves are used for detecting natural events, such as earthquakes, volcanic eruptions or severe storms. |
| `chk_sci9c10_el_sonar` | 9 | Explains that in sonar ultrasonic waves are sent into water and the reflected waves are used to find the distance, direction or speed of underwater objects. |
| `chk_sci9c11_pl_insect` | 9 | Describes how flowers suit insect pollination, for example with bright colours, nectar or fragrance to attract insects, and sticky or spiny pollen that clings to them. |
| `chk_sci9c11_ma_glands` | 9 | States that glands such as the seminal vesicles and prostate add fluids that nourish the sperm and help them move. |
| `chk_sci9c11_mn_cycle` | 9 | States that the menstrual cycle repeats about every month, beginning at puberty and continuing till menopause. |
| `chk_sci9c11_pg_health` | 9 | States that during pregnancy a woman should take care of her health, for example with a balanced diet, regular check-ups or rest. |
| `chk_sci9c12_cs_fungi` | 9 | Explains that fungi do not move, like plants, but are heterotrophic and absorb their food, so they were placed in a separate kingdom. |
| `chk_sci9c12_pr_role` | 9 | States that protists matter in nature, for example by producing oxygen, being food for small animals or acting as decomposers. |
| `chk_sci9c12_pl_thallo` | 9 | States that thallophytes are among the simplest plants, mostly in water or moist places, with a simple body called a thallus. |
| `chk_sci9c12_ar_skeleton` | 9 | States that arthropods have a hard external skeleton, which protects them, reduces water loss or supports their muscles. |
| `chk_sci9c12_bn_why` | 9 | States that scientists use a universal naming system called binomial nomenclature, in which every organism has a scientific name of two parts. |
| `chk_sci9c12_td_domains` | 9 | States that Carl Woese used genetic data to propose the three domain system: Bacteria, Archaea and Eukarya. |
| `chk_sci9c13_si_warming` | 9 | States that a rise in atmospheric temperature could melt glaciers and polar ice, raising sea levels and flooding low-lying or coastal places. |
| `chk_sci9c13_uh_why` | 9 | Explains that cities have more built-up areas, such as steel, concrete or asphalt, that absorb and hold heat, so they are warmer than rural areas. |
| `chk_sci9c13_at_strat` | 9 | States that in the stratosphere ozone absorbs UV rays, so temperature rises with height there. |
| `chk_sci9c13_nc_gas` | 9 | States that the atmosphere is the largest store of nitrogen, but living things cannot use N2 directly until it is changed into other compounds. |
| `chk_sci9c13_hi_eutro` | 9 | States that overuse of fertilisers adds too much nitrogen to rivers and lakes, causing algal blooms that use up the oxygen and kill fish, called eutrophication. |
| `chk_sci9c2_wall_need` | 9 | States that plants cannot move, so they need a rigid structure to stand upright and withstand stresses such as wind and rain. |
| `chk_sci9c4_vta_example` | 9 | States that for constant acceleration the displacement is the area under the line, made of a rectangle plus a triangle. |
| `chk_sci9c4_brk_example` | 9 | States that a car going faster travels much farther before it stops, as in the example: 28.1 m from 54 km/h but 112.5 m from 108 km/h. |
| `chk_sci9c6_gal_mistake` | 9 | States that people long believed, wrongly, that a moving object needs a force to keep it moving. |
| `chk_sci9c6_gal_inertia` | 9 | States that inertia is the tendency of objects to resist change in their state of rest or uniform motion, and that Newton used it in his first law. |
| `chk_sci9c7_pe_spring` | 9 | States that a stretched or compressed spring stores energy because of its changed shape, and gives it out as movement when released. |
| `chk_sci9c8_el_setup` | 9 | Describes the experiment: Thomson applied a high voltage across a glass tube with very little gas and saw cathode rays moving from the cathode to the anode. |
| `chk_sci9c9_dp_postulates` | 9 | States Dalton's postulates that matter is made of tiny atoms that cannot be divided, created or destroyed, and that atoms of one element are identical. |
| `chk_sci9c9_mb_bond` | 9 | States that atoms combine because the arrangement is more stable with lower energy, and the force holding them together is called a chemical bond. |
| `chk_sci9c9_nm_list` | 9 | Gives the prefixes for numbers of atoms, such as mono- (1), di- (2), tri- (3) and tetra- (4). |
| `chk_ss9a5_et_dharma` | 9 | States that dharma means right conduct, duty or justice, not religion or ritual worship. |
| `chk_ss9b1_or_relief` | 9 | States that the ocean floor has landforms such as mountains, valleys, plateaus and trenches, called submarine or ocean relief. |
| `chk_ss9b1_wv_what` | 9 | Defines a wave as the rising and falling of the ocean surface, caused mainly by winds blowing across the water. |
| `chk_ss9b1_td_types` | 9 | Explains tides as the regular rise and fall of the sea, with spring tides when the Sun, Earth and Moon are in line and neap tides when their pulls are in different directions. |
| `chk_ss9b1_td_uses` | 9 | States uses of tides, such as helping ships enter harbours, bringing fish close to shore or generating electricity. |
| `chk_ss9b1_cu_causes` | 9 | States that ocean currents are continuous streams of water in definite directions, caused by things such as winds, the Earth's rotation or differences in temperature and salinity. |
| `chk_ss9b1_cu_effects` | 9 | States that currents affect climate and fishing, for example a warm current keeping a cold coast ice-free, or good fishing grounds where warm and cold currents meet. |
| `chk_ss9b1_ew_purpose` | 9 | States that early warning systems detect dangers such as cyclones and tsunamis and warn people in time to evacuate. |
| `chk_ss9b1_ew_tsunami` | 9 | Describes how tsunami warnings work: instruments detect the undersea earthquake or the waves, and an alert is sent quickly to governments and the public. |
| `chk_ss9b1_mz_inner` | 9 | Describes the inner zones: in territorial waters a country has almost complete control, though foreign ships may pass peacefully, and in the contiguous zone beyond it has limited control. |
| `chk_ss9b1_mz_outer` | 9 | Describes the outer zones: in the EEZ a country has special rights to resources such as fish, oil and gas, while the high seas belong to no country. |
| `chk_ss9b2_bm_def` | 9 | Defines biomes as large natural regions where certain plants and animals live under similar climatic conditions, and says an ecosystem is a smaller unit within one. |
| `chk_ss9b2_fg_grass` | 9 | Describes grasslands as open areas of grass with few trees, found where rainfall is moderate, too little for dense forests. |
| `chk_ss9b2_dt_tundra` | 9 | Describes the tundra as the coldest biome, with frozen soil (permafrost) that prevents trees, so only small plants such as mosses, lichens and shrubs grow. |
| `chk_ss9b2_bp_pyramid` | 9 | Explains that a biome pyramid has producers at the base and consumers above, and that energy decreases going up because some is lost as heat at each level. |
| `chk_ss9b2_bd_def` | 9 | Defines biodiversity as the variety of life on Earth, such as plants, animals, microorganisms and the ecosystems they live in. |
| `chk_ss9b2_et_def` | 9 | Defines forest ecotourism as responsible travel in which people enjoy nature while helping conservation or local people. |
| `chk_ss9b2_fl_dwellers` | 9 | States that forest dwellers help conserve forests, for example through traditional knowledge, sacred groves or protection movements such as the Bishnoi and Chipko movements. |
| `chk_ss9b2_gi_def` | 9 | Defines a GI tag as a right that marks a product as coming from a specific place, which gives it its special quality or reputation. |
| `chk_ss9b2_gi_benefit` | 9 | States that GI tagging protects products that belong to a region and gives local communities economic benefits. |
| `chk_ss9b2_fc_support` | 9 | States that the Forest Rights Act recognises forest communities' rights over forest land and resources, and that Joint Forest Management lets them protect forests and share the produce. |
| `chk_ss9b2_ml_rights` | 9 | States that Mendha Lekha was the first village in India to gain rights over its forest, and that its decisions are made together through the Gram Sabha. |
| `chk_ss9b2_ec_def` | 9 | Defines ecological commons as natural resources, such as forests, rivers or grazing lands, shared and used collectively by the whole community. |
| `chk_ss9b3_rr_resilience` | 9 | Defines resilience as the capacity to survive and adapt in hard times while keeping one's traditions. |
| `chk_ss9b3_rr_resistance` | 9 | Defines resistance as actively opposing a threat to protect things such as power, territory or identity, for example by warfare, alliances or negotiation. |
| `chk_ss9b3_er_resistance` | 9 | States that Indian rulers fought back against the early Arab and Turkish invaders, and that parts of India such as Odisha, Assam and the south stayed free of Turkic control. |
| `chk_ss9b3_sl_resist` | 9 | States that the Sultanate's expansion met stiff resistance from rulers such as the Yādavas, Rajputs, Kākatīyas and Hoysālas, who wanted to protect their power and their culture. |
| `chk_ss9b3_mw_rajputs` | 9 | States that some Rajputs, like Mewar, kept resisting the Mughals while others, like Amber, cooperated with them. |
| `chk_ss9b3_mw_pratap` | 9 | States that Mahārāṇā Pratāp of Mewar fought the Mughals at Haldighati, then used guerrilla warfare in the hills and won back most of his territory. |
| `chk_ss9b3_ah_strategy` | 9 | States that the Ahom kingdom of Assam stayed independent for centuries by using the local terrain, such as forests, rivers and the monsoon, rather than direct battle. |
| `chk_ss9b3_vj_rise` | 9 | States that Harihara and Bukkā founded Vijayanagara to check the Sultanate's expansion into the south. |
| `chk_ss9b3_vj_peak` | 9 | States that Vijayanagara grew rich and was at its peak under Kṛiṣhṇadevarāya, and was later defeated at Talikota by the Deccan sultanates. |
| `chk_ss9b3_mt_swarajya` | 9 | States that the Maratha state under Chhatrapati Śhivājī rested on swarājya, self-rule free of external control. |
| `chk_ss9b3_mt_forts` | 9 | States that Maratha hill forts were bases for guerrilla warfare, good for swift attacks, safe retreats and holding out in long sieges. |
| `chk_ss9b3_sk_origin` | 9 | States that Guru Nānak founded Sikhism, and that the Mughal executions of Guru Arjan Dev and Guru Tegh Bahādur made the Sikhs firm in resisting persecution. |
| `chk_ss9b3_sk_institutions` | 9 | States that the Sikh Gurus joined spiritual and worldly authority, and that Guru Gobind Singh founded the Khalsa as a body ready to fight. |
| `chk_ss9b3_jt_causes` | 9 | States that the Jats, a farming community, grew resentful of the Mughals because of heavy taxes, exploitation or Aurangzeb's religious policies. |
| `chk_ss9b3_jt_course` | 9 | States that the Jats rebelled against the Mughals more than once under leaders such as Gokul Jat, and that their resistance continued even after defeats. |
| `chk_ss9b3_bk_resilient` | 9 | States that Bhakti was resilient: when temples were restricted or destroyed, devotees kept their faith in ways such as songs, chanting and community gatherings that were hard to suppress. |
| `chk_ss9b3_tp_roles` | 9 | States that temples were centres of more than worship, such as the economy, finance, political authority, or education and culture. |
| `chk_ss9b3_tp_resilience` | 9 | States that many temples were destroyed in invasions, yet rulers and communities restored them or changed how they were built to keep them safe. |
| `chk_ss9b3_ag_revenue` | 9 | States that land revenue was the state's main income, and that its collection became strict and exploitative. |
| `chk_ss9b3_tr_networks` | 9 | States that trade grew both over land, with caravans and banjārās, and by sea across the Indian Ocean. |
| `chk_ss9b4_gv_def` | 9 | States that democratic governance puts citizens at the centre and rests on principles such as transparency, accountability, participation or the rule of law. |
| `chk_ss9b4_gv_diff` | 9 | Distinguishes government (the institutions and people that hold political power) from governance (the process by which decisions are made and carried out). |
| `chk_ss9b4_ev_colonial` | 9 | States that colonial institutions largely continued after independence, but India framed its Constitution in the spirit of its own values. |
| `chk_ss9b4_ev_tradition` | 9 | States that Indian governance draws on traditional values, for example rājadharma, the ruler's duty to protect the people, national mottoes from old texts, or Gandhi's Rām Rājya. |
| `chk_ss9b4_eg_def` | 9 | Defines e-governance as the use of information and communication technology by governments to provide services, making governance quicker, more convenient or more transparent. |
| `chk_ss9b4_pp_public` | 9 | States that a policy is 'public' when public institutions make it for the benefit of society as a whole, unlike the policy of a school, company or family. |
| `chk_ss9b4_ps_def` | 9 | Distinguishes a policy (the broad goal or direction), a programme (the plan for achieving it) and a scheme (a specific action that delivers benefits to people). |
| `chk_ss9b4_sh_roles` | 9 | States that policy needs the combined efforts of citizens, elected representatives and officials, each with its own part to play. |
| `chk_ss9b4_co_levels` | 9 | States that in a large, diverse country policies need planning and coordination at several levels, such as the Union, the states and the districts. |
| `chk_ss9b5_pf_def` | 9 | Defines personal finance as planning and managing one's own money, deciding how much to spend, save and invest. |
| `chk_ss9b5_sv_investing` | 9 | Defines investing as putting savings into assets to earn returns, so that the money grows faster than inflation instead of losing its value. |
| `chk_ss9b5_cp_def` | 9 | Defines compounding as earning returns not only on the original money but also on the returns already earned. |
| `chk_ss9b5_cp_early` | 9 | Explains that a person who starts saving earlier ends with much more, because the returns have longer to earn more returns. |
| `chk_ss9b5_io_safe` | 9 | Describes fixed deposits as a lump sum kept for a fixed period at a fixed interest rate, and bonds as loans to the government or companies for regular interest. |
| `chk_ss9b5_io_market` | 9 | Explains that shares are part ownership of a company, with higher risk but possibly higher returns, and that mutual funds pool many investors' money in a mix of assets to spread the risk. |
| `chk_ss9b5_rr_tradeoff` | 9 | Explains the risk-return trade-off: lower risk usually means lower returns and higher possible returns mean higher risk. |
| `chk_ss9b5_in_principle` | 9 | Explains that insurance protects against uncertain losses: a person pays a regular premium and the insurer pays for covered losses, from a common pool. |
| `chk_ss9b5_bc_credit` | 9 | States that credit is helpful for productive purposes, such as an education loan, but harmful when misused, because it leads to a debt burden. |
| `chk_ss9b5_tx_types` | 9 | Defines taxes as compulsory payments to the government, and distinguishes direct taxes, such as income tax, from indirect taxes added to prices, such as GST. |
| `chk_ss9b5_tx_progressive` | 9 | Explains that income tax is progressive: people with higher incomes pay at higher rates, because they can contribute more. |
| `chk_ss9b5_sl_system` | 9 | Explains that India uses a slab system in which income is divided into ranges, each taxed at its own rate. |
| `chk_ss9b5_sl_calc` | 9 | Works out tax by slabs: the standard deduction is taken off the salary, each part of the income is taxed at its slab's rate, and the amounts are added up. |
| `chk_ss9b6_en_def` | 9 | Defines entrepreneurship as turning an idea into a business venture by seeing an opportunity and taking risks. |
| `chk_ss9b6_ea_lijjat` | 9 | Describes Lijjat Papad: a few homemakers started it with very little borrowed money, as a cooperative in which every member is an owner, and it grew to thousands of women. |
| `chk_ss9b6_ea_oberoi` | 9 | Explains that Mohan Singh Oberoi rose from hotel desk clerk to hotel owner by learning the work and taking a bold risk with his savings. |
| `chk_ss9b6_bp_def` | 9 | Defines a business plan as a written document that explains the goals of a business and the steps to achieve them. |
| `chk_ss9b6_bp_market` | 9 | Describes the first planning considerations: understanding what customers need and planning the money, such as the initial investment. |
| `chk_ss9b6_pc_ops` | 9 | Explains that a plan covers things such as the location, how many people to hire, and prices that cover costs and still give a profit. |
| `chk_ss9b6_pc_market_risk` | 9 | Explains that promotion spreads awareness of a business, and that every venture faces challenges and risks, such as competition or rising costs. |
| `chk_ss9b6_fa_overview` | 9 | Defines functional areas as departments focused on distinct tasks, such as management and operations, finance, human resources and marketing, which work together. |
| `chk_ss9b6_fin_money` | 9 | Defines finance as managing a business's money, and distinguishes fixed costs, which stay the same, from variable costs, which change with output. |
| `chk_ss9b6_fin_profit` | 9 | Explains that the profit and loss account shows profit or loss over a period, with profit = total revenue minus total expenses. |
| `chk_ss9b6_ch_roots` | 9 | States that entrepreneurship in India has deep roots in traditional communities that passed down skills and trade, such as the Chettiars of Tamil Nadu, who were traders and bankers. |
| `chk_ss9b6_ch_traits` | 9 | Gives strengths of the Chettiars, such as business ethics and trust, careful accounting, or putting profits back into trade and the community. |
| `chk_ss9b6_st_meaning` | 9 | Defines a startup as a young company offering an innovative product or service, and says failure is possible but teaches lessons. |
| `chk_ss9b6_st_contribution` | 9 | States that India is one of the world's largest startup ecosystems, and that startups create jobs and help the economy grow, with government support. |
| `chk_ss9a1_ss_def` | 9 | Defines Social Science as the systematic study of human society: how people live together and why events happen. |
| `chk_ss9a1_dl_systems` | 9 | States that even simple daily activities depend on many systems, such as government, the economy, cooperation between people or the natural environment. |
| `chk_ss9a1_kt_traditions` | 9 | Describes India's knowledge traditions, for example valuing questioning and reasoning, seeing nature as connected or the world as one family, or the Arthaśhāstra on ruling. |
| `chk_ss9a1_di_group` | 9 | States that society is too complex for one field, so Social Science is a group of related disciplines, each looking at a different aspect of human life. |
| `chk_ss9a1_gh_hist` | 9 | States that History studies the human past and how things changed over time, using evidence and scientific tools such as carbon-14 dating. |
| `chk_ss9a1_gh_sources` | 9 | Distinguishes types of historical sources, such as literary, archaeological, inscriptions, and coins. |
| `chk_ss9a1_pe_pol` | 9 | States that Political Science studies governance: how power is shared and how decisions are made and carried out. |
| `chk_ss9a1_wy_civic` | 9 | States that understanding how governments work and decisions are made prepares citizens to take part responsibly in civic life. |
| `chk_ss9a1_fs_skills` | 9 | States that Social Science helps us deal with issues such as climate change or social harmony, and is about understanding people and society rather than memorising. |
| `chk_ss9a2_pt_layers` | 9 | Names the Earth's layers (crust, mantle and core), and states that the outer rocky part rests on a semi-molten layer that lets the plates move. |
| `chk_ss9a2_pb_cause` | 9 | States that tectonic plates are moved by convection currents in the mantle, where hot material rises and cooler material sinks. |
| `chk_ss9a2_pb_convdiv` | 9 | Describes convergent boundaries, where plates collide and make mountains or volcanoes, and divergent boundaries, where plates move apart and new crust forms. |
| `chk_ss9a2_rf_ring` | 9 | States that most earthquakes and volcanoes occur along plate boundaries, especially around the Pacific in the Ring of Fire. |
| `chk_ss9a2_wt_types` | 9 | Distinguishes physical weathering (by temperature, frost or wind), chemical weathering (by reactions with water, air or acids) and biological weathering (by plants, animals or micro-organisms). |
| `chk_ss9a2_ag_agents` | 9 | States that agents such as running water, glaciers, wind, waves and groundwater wear down, carry and deposit material. |
| `chk_ss9a2_ag_river` | 9 | Describes landforms that a river makes along its course, such as V-shaped valleys and waterfalls near its start, meanders or floodplains in the middle, and deltas near its end. |
| `chk_ss9a2_ag_delta` | 9 | States that a delta forms at a river's mouth where sediment is deposited, and that a meander is a bend made by erosion on the outer bank and deposition on the inner bank. |
| `chk_ss9a2_al_wind_ground` | 9 | Names landforms made by wind, such as dunes, and by underground water, such as caves, stalactites or sinkholes. |
| `chk_ss9a2_la_landslide` | 9 | States that landslides happen when slopes become unstable, from natural causes such as heavy rain or earthquakes and human causes such as deforestation, mining or road building. |
| `chk_ss9a2_la_avalanche` | 9 | States that avalanches are caused by snow on steep slopes becoming unstable, for example from heavy snowfall, a sudden rise in temperature, wind, earthquakes or human activity. |
| `chk_ss9a2_gd_dust` | 9 | States that dust storms occur when strong winds lift loose dry soil, helped by conditions such as drought, low rainfall or lack of plants. |
| `chk_ss9a3_at_role` | 9 | States that the atmosphere protects life from the Sun's harmful radiation and keeps the temperature right by trapping some heat. |
| `chk_ss9a3_ly_trop` | 9 | States that the troposphere is the lowest layer, where temperature falls with height and nearly all weather occurs. |
| `chk_ss9a3_ly_strat_meso` | 9 | States that the stratosphere holds the ozone layer that filters harmful radiation, and that the mesosphere is where most meteorites burn up. |
| `chk_ss9a3_up_thermo` | 9 | States that in the thermosphere temperature rises rapidly with height, and gives a feature of it such as auroras or radio waves being reflected back to Earth. |
| `chk_ss9a3_wc_def` | 9 | Distinguishes weather (conditions of the atmosphere from day to day) from climate (the usual weather of a large area over many years). |
| `chk_ss9a3_wd_pressure` | 9 | States that air pressure is the weight of air, that warm rising air makes low pressure and cold sinking air makes high pressure. |
| `chk_ss9a3_wd_breeze` | 9 | States that wind is the movement of air from high to low pressure, and that the breeze blows from sea to land by day and from land to sea at night. |
| `chk_ss9a3_sn_imd` | 9 | States that India's climate is tropical monsoon with four seasons: winter, summer, the rainy or monsoon season and the season after the monsoon. |
| `chk_ss9a3_mo_sw` | 9 | Explains that in the south-west (summer) monsoon land heats faster than the sea, creating low pressure, so moist winds blow from the ocean to the land and bring most of India's rain. |
| `chk_ss9a3_mo_ne` | 9 | Explains that in the north-east (winter) monsoon the land cools faster, so dry winds blow from land to sea, bringing little rain except to the eastern coast. |
| `chk_ss9a3_cc_cause` | 9 | States that climate change is caused mainly by human activities, such as burning fossil fuels or cutting forests, that increase greenhouse gases and warm the Earth. |
| `chk_ss9a3_cc_action` | 9 | States that tackling climate change needs collective efforts, such as renewable energy, protecting forests or reducing our carbon footprint. |
| `chk_ss9a3_pj_causes` | 9 | States that the Punjab floods had natural causes, such as very heavy rain, and human-made causes, such as weak embankments or building too close to rivers. |
| `chk_ss9a4_es_sources` | 9 | States that most of human history is before writing, so it is known from archaeological evidence such as tools, while later periods also have written records. |
| `chk_ss9a4_es_evolution` | 9 | Distinguishes biological evolution (slow physical and genetic change) from cultural evolution (changes in tools, technology and ways of living, such as farming). |
| `chk_ss9a4_an_dispersal` | 9 | States that humans evolved in Africa, and that Homo erectus and later Homo sapiens left Africa and spread to other places. |
| `chk_ss9a4_an_ancestors` | 9 | States that archaeologists use clues such as tools, bones and fossils, and that our ancestors made better and better stone tools. |
| `chk_ss9a4_pl_tools` | 9 | States that people lived in the Indian subcontinent over a million years ago and made stone tools such as handaxes and cleavers. |
| `chk_ss9a4_pl_culture` | 9 | States that later hunter-gatherers made smaller and better tools, such as the bow and arrow, and expressed themselves in ways such as cave paintings or beads. |
| `chk_ss9a4_ml_climate` | 9 | States that around 12000 years ago the climate became warmer, so forests and grasslands spread and there was more food. |
| `chk_ss9a4_ml_life` | 9 | States that Mesolithic people used very small stone tools (microliths) and lived by things such as fishing, hunting small animals and gathering. |
| `chk_ss9a4_nr_shift` | 9 | States that people slowly changed from hunting and gathering to producing food by growing plants and keeping animals, called the Neolithic revolution. |
| `chk_ss9a4_nr_features` | 9 | States that Neolithic people made farming tools and pottery and set up the first villages. |
| `chk_ss9a4_eh_copper` | 9 | States that people learnt to extract copper, and that copper tools raised production and prosperity. |
| `chk_ss9a4_mp_rivers` | 9 | States that the early civilisations (Harappan, Mesopotamian, Egyptian and Chinese) arose in river plains. |
| `chk_ss9a4_eg_nile` | 9 | States that the Nile's yearly flood left fertile soil that made farming possible in Egypt. |
| `chk_ss9a4_eg_pharaoh` | 9 | States that pharaohs ruled Egypt and were buried in pyramids, because the Egyptians believed in a life after death if the body was preserved. |
| `chk_ss9a4_ch_growth` | 9 | States that Chinese civilisation grew along rivers, the Huang He and the Yangtze, and was ruled by dynasties such as the Shang and Zhou. |
| `chk_ss9a5_ss_def` | 9 | Defines a society as people living in social relationships, sharing things such as territory and culture, and a State as an organised political system based on rules and laws. |
| `chk_ss9a5_ss_vedic` | 9 | States that Vedic literature shows early society organised into clans (janas), with the rājā as a chief who led and protected the group. |
| `chk_ss9a5_as_three` | 9 | Names and distinguishes the Vedic assemblies: the sabhā (smaller, of elders), the samiti (larger, of the people) and the vidhata (a popular gathering). |
| `chk_ss9a5_jp_janapada` | 9 | Explains that janapadas marked a shift from identity based on kinship to identity based on territory, and that larger mahājanapadas such as Magadha followed. |
| `chk_ss9a5_kg_ideals` | 9 | States ideals of kingship from early texts, such as an active king, judging impartially, protecting the people or doing them good. |
| `chk_ss9a5_kg_duties` | 9 | States that the king's main duties were to protect his subjects and administer justice, and that his power was not always absolute. |
| `chk_ss9a5_pi_terms` | 9 | States that early rulers thought of India as one whole, shown by terms such as Jambudvīpa, Bhāratavarṣha or chakravarti kṣhetra. |
| `chk_ss9a5_sg_council` | 9 | States that the king did not rule alone but was advised and supported by a council of ministers. |
| `chk_ss9a5_ad_layers` | 9 | States that kingdoms were divided into levels such as provinces, districts and villages, with officers at each level. |
| `chk_ss9a5_vg_functions` | 9 | States that Chola village assemblies settled disputes and handled local matters, such as revenue, irrigation or roads, on their own. |
| `chk_ss9a5_vg_ballot` | 9 | Describes the Kudavolai system: names written on palm leaves are put in a pot and a child draws them in public to choose the village's representatives. |
| `chk_ss9a5_et_principles` | 9 | States that ethics form the basis of law and life, and describes samatva (the same supreme consciousness in all) or ṛita (the cosmic order). |
| `chk_ss9a5_vj_flexible` | 9 | States that early Vedic texts show no fixed social status by birth, and that people's occupations were flexible. |
| `chk_ss9a5_vj_varna_jati` | 9 | Explains the four varṇas by their roles, and that jātis emerged later and became many. |
| `chk_ss9a5_fm_family` | 9 | Describes the family (kula) as the basic unit of society, and names the stages (āśhramas) or the aims (puruṣhārthas) of life. |
| `chk_ss9a5_fm_women` | 9 | States that women held a respected position in the Vedic period, and that their position later declined or changed. |
| `chk_ss9a5_ed_aims` | 9 | States that early Indian education was holistic, building character and inner values, not only preparing for a career. |
| `chk_ss9a5_ed_system` | 9 | Describes the gurukula with its close guru-śhiṣhya relationship and the wide range of subjects taught, or the centres of higher learning that drew students from far away. |
| `chk_ss9a5_ec_agri` | 9 | States that agriculture was the backbone of the economy, that land tax was a share of the produce, and that farming was helped by irrigation works. |
| `chk_ss9a5_ec_trade` | 9 | States that trade expanded along land routes and through ports, including trade with Rome. |
| `chk_ss9a5_ec_guilds` | 9 | States that guilds (śhreṇīs) were associations of traders and craftspeople that set the quality and prices of goods and could also act as banks. |
| `chk_ss9a6_dt_roots` | 9 | States that democratic ideas are old in India, seen in things such as the Vedic assemblies, the gaṇas or the Bauddha Saṁghas, where people discussed and decided together. |
| `chk_ss9a6_ps_sovereignty` | 9 | States that popular sovereignty means the state gets its authority from the people, who elect governments in free and fair elections where every adult can vote. |
| `chk_ss9a6_ps_law` | 9 | States that the rule of law means everyone is equal before the law and no one is above it. |
| `chk_ss9a6_fr_separation` | 9 | States that the legislature makes laws, the executive implements them and the judiciary interprets them, so that power is not concentrated in one place. |
| `chk_ss9a6_ac_account` | 9 | States that democratic governments are answerable to citizens, for example through elections, public debate or the RTI Act, which lets people ask for information. |
| `chk_ss9a6_ac_parties` | 9 | States that in a multi-party system several parties contest elections, and the party or coalition with more than half the seats forms the government. |
| `chk_ss9a6_td_direct_rep` | 9 | Distinguishes direct democracy, where citizens decide themselves, from representative democracy, where they elect people to decide for them. |
| `chk_ss9a6_td_parl_pres` | 9 | Distinguishes parliamentary democracy (the executive is part of and answers to the legislature) from presidential democracy (the President is elected separately and is independent of the legislature). |
| `chk_ss9a6_ld_scale` | 9 | States that Indian democracy works on a huge scale, for example in its number of voters, polling stations, languages or parties. |
| `chk_ss9a6_ld_grassroots` | 9 | States that participatory democracy goes beyond elections, with people taking part in local bodies such as councils or the Gram Sabha. |
| `chk_ss9a6_wv_vote` | 9 | States that women in countries such as Britain and the USA won the vote only after long struggles, whereas India gave it to men and women alike from the start. |
| `chk_ss9a6_wv_reserve` | 9 | States that the Constitution reserves at least one-third of the seats in Panchayats and Municipalities for women. |
| `chk_ss9a6_mc_media` | 9 | States that the media informs people and raises public issues, and is called the fourth pillar of democracy. |
| `chk_ss9a6_mc_civil` | 9 | States that democratic practice extends beyond government, and that civil society groups link citizens and the State, for example through campaigns, PIL or laws such as the RTI Act. |
| `chk_ss9a6_ch_challenges` | 9 | States that democracy needs constant care, and faces challenges such as misinformation, illiteracy, inequality, poverty or discrimination. |
| `chk_ss9a6_yc_informed` | 9 | States that a young citizen should stay well informed from authentic sources and use the internet responsibly. |
| `chk_ss9a6_yc_process` | 9 | States that democracy is a continuous process whose strength depends on informed, responsible citizens. |
| `chk_ss9a7_em_periodic` | 9 | States that regular elections are at the core of democracy, because they let citizens choose representatives and hold them accountable. |
| `chk_ss9a7_em_types` | 9 | Distinguishes direct elections, such as the Lok Sabha, where people vote themselves, from indirect elections, such as the President, where elected representatives vote. |
| `chk_ss9a7_es_fptp` | 9 | States that in the First-Past-The-Post system used for the Lok Sabha each voter chooses one candidate and the one with the most votes wins, even with less than half. |
| `chk_ss9a7_es_pr` | 9 | States that in proportional representation seats are given in proportion to the votes received, and that India uses it for elections such as the Rajya Sabha or the President. |
| `chk_ss9a7_dl_need` | 9 | States that constituency boundaries must change as population changes, or some MPs would represent far more people than others. |
| `chk_ss9a7_dl_def` | 9 | Defines delimitation as fixing the number of seats and the boundaries of constituencies so that each seat has about the same population. |
| `chk_ss9a7_ec_status` | 9 | States that the Election Commission is an independent constitutional body that controls the whole election process. |
| `chk_ss9a7_fi_fair` | 9 | States that elections must be fair and transparent, or people lose trust in them. |
| `chk_ss9a7_df_def` | 9 | Defines defection as an elected member leaving the party on whose ticket they were elected, for example to join another party. |
| `chk_ss9a7_df_law` | 9 | States that the Anti-Defection Law aims to keep governments stable, and that a legislator who leaves the party or defies its whip can be disqualified. |
| `chk_ss9a8_sc_resources` | 9 | States that resources are limited but can be used in different ways, so people must decide how best to use them for unlimited wants. |
| `chk_ss9a8_ed_deals` | 9 | States that economics is about how people choose to use limited resources to satisfy their needs and wants. |
| `chk_ss9a8_oc_def` | 9 | Defines opportunity cost as the value of what is given up when one alternative is chosen. |
| `chk_ss9a8_oc_ppc` | 9 | States that the Production Possibility Curve shows the trade-off between two goods, each point being the most that can be made with the resources used fully. |
| `chk_ss9a8_wp_what` | 9 | States that scarcity gives rise to the questions what, how and for whom to produce, and that 'what to produce' decides which goods to make and how much. |
| `chk_ss9a8_hp_methods` | 9 | States that 'how to produce' means choosing between labour-intensive production, which uses more workers, and capital-intensive production, which uses more machines. |
| `chk_ss9a8_pm_planned` | 9 | Describes a planned economy: a central authority makes the major decisions and owns most resources, so there is little competition or reason to innovate. |
| `chk_ss9a8_mx_def` | 9 | Defines a mixed economy as one that combines private ownership with government regulation and a public sector. |
| `chk_ss9a8_mx_india` | 9 | States that after Independence India had a state-led economy with licences and a large public sector, and that the reforms of 1991 opened it to private enterprise and trade. |
| `chk_ss9a9_dm_law` | 9 | States the Law of Demand: when price rises the quantity demanded falls, and when price falls it rises. |
| `chk_ss9a9_sp_law` | 9 | States the law of supply: sellers offer more as the price rises and less as it falls. |
| `chk_ss9a9_sp_market` | 9 | States that market supply is the sum of all sellers' supplies, and that prices rise when supply is less than demand and fall when it is more. |
| `chk_ss9a9_sd_factors` | 9 | States that supply depends on how profitable other goods are and on the number of sellers. |
| `chk_ss9a9_sd_tech` | 9 | States that better technology lowers cost and raises supply, and that producers change supply according to what they expect. |
| `chk_ss9a9_gv_regulation` | 9 | States that governments regulate unfair practices, for example with maximum prices for essentials, a minimum wage or control of monopolies. |
| `chk_ss9a9_gv_public` | 9 | States that public goods, such as roads, streetlights or defence, are provided by the government because private firms would not make a profit from them. |
| `chk_ss9a9_li_prices` | 9 | States that fixing prices too low can have bad effects, because producers supply less and there are shortages. |
| `chk_ss9a9_li_burden` | 9 | States that too many rules, licences and controls burden businesses and reduce the incentive to invest in new ideas. |

## Plain wording, later on 2 January 2027

2,272 checks of Classes 9 and 10 were then put in everyday words, one idea each, 16 words on average. Many checks listed above are among
them, so the "Now" column of the sections above can be out of date; the chapter JSON has the current text. 124 checks went back to the
earlier wording because the plain one gave the point for an idea the answer had not said. Method and results: last section of
[MODEL_REPORT.md](MODEL_REPORT.md).
