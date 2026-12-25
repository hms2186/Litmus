//
//  ConceptDiagrams.swift
//  The diagrams (images in the asset catalog) that go with the Class 10 Science concepts of chapters
//  1 to 5 and the Class 9 Science concepts of chapters 2 to 6. A concept's flashcard shows its first diagram;
//  any others get a card of their own, so no diagram is lost when a chapter moves to the compiled curriculum.
//

import SwiftUI

struct ConceptDiagram {
    let image: String
    let title: String
    let note: String
}

enum ConceptDiagrams {

    /// The diagrams for a compiled concept, in the order they appear in the chapter.
    static func diagrams(for conceptId: String) -> [ConceptDiagram] {
        table[conceptId] ?? []
    }

    /// Diagrams drawn for Litmus. The rest are based on NCERT figures.
    private static let originals: Set<String> = [
        "chem_rxn_hydrogen_apparatus", "chem_rxn_iron_copper_sulphate_setup", "chem_rxn_barium_sulphate_precipitation",
        "chem_rxn_copper_oxidation", "chem_acid_zinc_hydrogen_test", "chem_acid_carbonate_co2_test", "chem_acid_circuit_conductivity",
        "chem_acid_hcl_gas_litmus_test", "chem_acid_corrosive_warning_sign", "chem_salt_chlor_alkali_process", "chem_salt_water_crystallisation",
        "chem_metal_heat_conduction", "chem_metal_electrical_conductivity", "chem_metal_ionic_salt_heating_spatula",
        "chem_metal_ionic_solution_conductivity", "chem_metal_electrolytic_refining_copper",
        "chem_metal_action_of_steam", "chem_metal_reactivity_displacement_test", "chem_metal_iron_rusting_conditions",
        "chem_carbon_h2_molecule", "chem_carbon_h2_single_bond", "chem_carbon_o2_double_bond", "chem_carbon_n2_triple_bond",
        "chem_carbon_methane_dot_structure", "chem_carbon_ethane_dot_structure", "chem_carbon_ethene_lewis_structure",
        "chem_carbon_micelle_formation", "chem_carbon_ester_formation_apparatus",
        "bio_life_leaf_cross_section", "bio_life_variegated_leaf_starch_test", "bio_life_stomata_open_closed",
        "bio_life_bell_jar_co2_experiment", "bio_life_nutrition_amoeba", "bio_life_human_alimentary_canal",
        "bio_life_limewater_exhaled_air_test", "bio_life_human_respiratory_system",
        "bio_life_human_heart_cross_section", "bio_life_double_circulation_scheme",
        "chem_rxn_slaked_lime_formation", "chem_rxn_lead_nitrate_decomposition", "chem_rxn_electrolysis_water",
        "chem_rxn_silver_chloride_sunlight", "chem_rxn_iron_copper_sulphate_result",
        "chem_acid_ph_scale_trends", "chem_acid_ph_substances_infographic",
        "bio9_cell_colocasia_stomata", "bio9_cell_potato_osmosis", "bio9_cell_solution_types",
        "bio9_cell_light_microscope", "bio9_cell_cradle_lily_plasmolysis", "bio9_cell_bacterial_cell",
        "bio9_cell_plant_cell", "bio9_cell_animal_cell", "bio9_cell_nucleus", "bio9_cell_cell_to_dna",
        "bio9_cell_protein_secretion", "bio9_cell_mitochondrion", "bio9_cell_chloroplast",
        "bio9_cell_membrane_structure", "bio_life_transpiration_water_movement", "bio_life_human_urinary_system",
        "bio_life_nephron_structure",
        "bio9_tissue_musculoskeletal_system", "bio9_tissue_joint_types", "bio9_tissue_surya_namaskar",
        "bio9_tissue_carrot_regeneration", "bio9_tissue_neuron", "bio9_tissue_onion_root_growth",
        "bio9_tissue_annual_rings", "bio9_tissue_stem_regrowth", "bio9_tissue_simple_permanent",
        "bio9_tissue_xylem_phloem", "bio9_tissue_connective", "bio9_tissue_muscle_types",
        "bio9_tissue_apical_meristems", "phy9_motion_distance_displacement", "phy9_motion_swimming_pool",
        "phy9_motion_in_a_plane", "phy9_motion_position_line", "phy9_motion_straight_line",
        "phy9_motion_track_shapes",
        "chem9_mix_salt_from_sea", "chem9_mix_saline_bottle", "chem9_mix_tyndall_beakers",
        "chem9_mix_muddy_water", "chem9_mix_uniform_solution", "chem9_mix_natural_crystals",
        "chem9_mix_solution_suspension_colloid", "chem9_mix_stadium_lights", "chem9_mix_distillation_steps",
        "chem9_mix_paper_chromatography", "chem9_mix_separating_funnel", "chem9_mix_camphor_sublimation",
        "chem9_mix_paperfuge", "chem9_mix_alum_coagulation", "chem9_mix_blood_centrifuged",
        "phy9_motion_merry_go_round", "phy9_motion_bus_acceleration", "phy9_motion_ball_thrown_up",
        "bio9_tissue_epithelial", "bio9_tissue_tissue_systems", "bio9_tissue_stem_section",
        "chem9_mix_crystal_on_thread", "chem9_mix_crystal_shapes", "chem9_mix_solubility_graph",
        "chem9_mix_product_labels", "chem9_mix_deg_bhapka", "chem9_mix_fractionating_column",
        "chem9_mix_centrifuge_top", "chem9_mix_lab_distillation", "phy9_force_push_on_desk",
        "phy9_force_cricket_catch", "phy9_force_cart_and_pulley", "phy9_force_graphs_constant_velocity",
        "phy9_force_graphs_at_rest", "phy9_force_block_spring_balance", "phy9_force_bicycle",
        "phy9_force_weighing_a_rock", "phy9_force_opposite_forces", "phy9_force_pushing_a_car",
        "phy9_force_four_forces", "phy9_force_kicking_a_ball", "phy9_force_two_boxes",
        "phy9_force_charged_balloons", "phy9_force_magnet_carts", "phy9_force_rocket_launch",
        "phy9_force_balloon_on_string", "phy9_force_canoe", "phy9_force_linked_balances",
        "phy9_force_external_forces",
        "phy9_force_rock_climber", "phy9_force_walking_shoe", "phy9_force_sliding_coins",
        "phy9_force_effects_of_force", "phy9_force_slingshot", "phy9_force_shopping_trolley",
        "phy9_force_lifting_a_bag", "phy9_force_steering_wheel", "phy9_force_robot_tug_of_war",
        "phy9_force_airbag", "phy9_force_falling_apple",
    ]

    /// What VoiceOver says for a diagram: only a figure based on the textbook is called an NCERT diagram.
    static func accessibilityLabel(for image: String?, title: String) -> String {
        image.map(originals.contains) == true ? "Diagram: \(title)" : "NCERT diagram: \(title)"
    }

    /// The panel behind a diagram. Most diagrams have dark or outlined labels and need white; the Class 9 pictures
    /// based on NCERT figures need a dark one.
    static func backdrop(for image: String) -> Color {
        image.hasPrefix("bio9_") && !originals.contains(image) ? Color(white: 0.17) : .white
    }

    private static func d(_ image: String, _ title: String, _ note: String) -> ConceptDiagram {
        ConceptDiagram(image: image, title: title, note: note)
    }

    private static let table: [String: [ConceptDiagram]] = [
        // Class 9 Science, chapter 2: Cell: The Building Block of Life
        "sci9_ch2_t1_c4": [d("bio9_cell_light_microscope", "Parts of a Light Microscope", "A light microscope has an eyepiece, body tube, objective lenses and stage, a lamp or mirror for light, and coarse and fine adjustment knobs to focus.")],
        "sci9_ch2_t1_c5": [d("bio9_cell_colocasia_stomata", "Stomata on a Leaf Surface", "The lower surface of a leaf, such as Colocasia, has many stomata: tiny pores, each between two guard cells.")],
        "sci9_ch2_t2_c2": [d("bio9_cell_potato_osmosis", "Potato Pieces in Water and Salt Solution", "The potato piece in plain water swells, while the piece in 20 per cent salt solution shrinks.")],
        "sci9_ch2_t2_c3": [d("bio9_cell_solution_types", "Cells in Three Kinds of Solution", "Cells keep their size in an isotonic solution, swell in a hypotonic one and shrink in a hypertonic one.")],
        "sci9_ch2_t2_c4": [d("bio9_cell_membrane_structure", "Structure of a Cell Membrane", "The cell membrane is a lipid bilayer with various types of proteins in it.")],
        "sci9_ch2_t2_c5": [d("bio9_cell_cradle_lily_plasmolysis", "Cradle Lily Leaf Cells", "In 20 per cent sugar solution the cell contents lose water and shrink away from the rigid cell wall.")],
        "sci9_ch2_t3_c1": [
            d("bio9_cell_bacterial_cell", "A Typical Bacterial Cell", "A bacterial cell is prokaryotic: its genetic material lies in the nucleoid, with no well-defined nucleus."),
            d("bio9_cell_plant_cell", "A Typical Plant Cell", "A plant cell is eukaryotic. It has a nucleus and organelles, and also a cell wall, chloroplasts and a large vacuole."),
            d("bio9_cell_animal_cell", "A Typical Animal Cell", "An animal cell is eukaryotic. It has a nucleus and membrane-bound organelles, but no cell wall.")],
        "sci9_ch2_t3_c3": [
            d("bio9_cell_nucleus", "Structure of a Nucleus", "The nucleus has a double-layered membrane with pores, and holds the nucleolus and chromatin."),
            d("bio9_cell_cell_to_dna", "From Cell to DNA", "The nucleus holds chromatin, which is organised into chromosomes before division. Chromosomes carry DNA.")],
        "sci9_ch2_t3_c5": [d("bio9_cell_protein_secretion", "Protein Processing and Secretion", "Proteins pass from the endoplasmic reticulum to the Golgi apparatus, which packs them into vesicles for secretion.")],
        "sci9_ch2_t3_c6": [d("bio9_cell_mitochondrion", "Structure of a Mitochondrion", "A mitochondrion has an outer membrane and a folded inner membrane; the folds are called cristae.")],
        "sci9_ch2_t3_c7": [d("bio9_cell_chloroplast", "Structure of a Chloroplast", "A chloroplast has an outer and an inner membrane around the stroma, with its own DNA and ribosomes.")],
        // Class 9 Science, chapter 3: Tissues in Action
        "sci9_ch3_t2_c2": [
            d("bio9_tissue_apical_meristems", "Where Apical Meristems Lie", "Apical meristems lie at the tips of the shoot and the roots. Their cells keep dividing, so the plant grows in length."),
            d("bio9_tissue_onion_root_growth", "Onion Roots With and Without Tips", "The uncut roots in Jar A keep growing. In Jar B the root tips were cut off, so the roots stopped growing in length.")],
        "sci9_ch3_t2_c3": [d("bio9_tissue_annual_rings", "Annual Growth Rings", "The rings on a cut trunk show how the tree grew in girth. Counting them gives an estimate of its age.")],
        "sci9_ch3_t2_c4": [d("bio9_tissue_stem_regrowth", "New Branches From a Cut Stem", "When the tip of a stem is cut, new branches grow from its nodes. The part between two nodes is an internode.")],
        "sci9_ch3_t3_c1": [d("bio9_tissue_stem_section", "Inside a Young Stem", "Permanent tissues sit in rings inside the stem. Xylem and phloem form bundles between the cortex and the central pith.")],
        "sci9_ch3_t3_c3": [d("bio9_tissue_simple_permanent", "Three Simple Permanent Tissues", "Parenchyma has thin walls, collenchyma has thickened corners, and sclerenchyma has thick walls with lignin.")],
        "sci9_ch3_t3_c6": [d("bio9_tissue_xylem_phloem", "Xylem and Phloem", "Xylem carries water and minerals up from the roots. Phloem carries food from the leaves to other parts.")],
        "sci9_ch3_t3_c8": [d("bio9_tissue_tissue_systems", "Three Tissue Systems", "The dermal system covers the plant, the ground system fills the space inside, and the vascular system carries water and food.")],
        "sci9_ch3_t4_c1": [d("bio9_tissue_epithelial", "Types of Epithelial Tissue", "Flat, cube-shaped and tall cells suit different jobs. Cilia are tiny hairs that move material along the surface.")],
        "sci9_ch3_t4_c2": [d("bio9_tissue_connective", "Blood, Bone and a Joint", "Blood has cells and platelets in liquid plasma, while bone is hard. At a joint, tendons join muscle to bone and ligaments join bone to bone.")],
        "sci9_ch3_t4_c4": [d("bio9_tissue_muscle_types", "Three Types of Muscle", "Skeletal muscle is striated and unbranched, smooth muscle has spindle-shaped cells, and cardiac muscle is branched.")],
        "sci9_ch3_t4_c5": [d("bio9_tissue_neuron", "Structure of a Neuron", "Dendrites receive signals, the cell body holds the nucleus, and the axon carries messages to the axon terminals.")],
        "sci9_ch3_t5_c1": [
            d("bio9_tissue_musculoskeletal_system", "Muscles and Skeleton", "Tendons join muscles to bones, and ligaments join bones to each other. Muscles pull on bones to move the joints."),
            d("bio9_tissue_surya_namaskar", "Surya Namaskar Poses", "The twelve poses of Surya Namaskar bend and stretch the body. Regular yoga helps keep muscles fit and joints flexible.")],
        "sci9_ch3_t5_c2": [d("bio9_tissue_joint_types", "Four Types of Joints", "Fixed joints do not move, pivot joints turn, hinge joints bend one way, and ball and socket joints move in many directions.")],
        "sci9_ch3_t6_c1": [d("bio9_tissue_carrot_regeneration", "A Carrot Plant From Root Cells", "Cells from a carrot root divide in a nutrient medium and can grow into a plantlet, then a complete plant.")],
        // Class 9 Science, chapter 4: Describing Motion Around Us
        "sci9_ch4_t1_c1": [
            d("phy9_motion_straight_line", "Motion in a Straight Line", "A swimmer in a lane, a car on a straight road, a train on a straight track and a falling ball all move in a straight line."),
            d("phy9_motion_position_line", "Position From a Reference Point", "Position is measured from the reference point O. Here one side of O is positive and the other side is negative.")],
        "sci9_ch4_t1_c2": [
            d("phy9_motion_distance_displacement", "Distance and Displacement", "The runner goes 100 m from O to A, then 60 m back to B. The distance is 160 m, but the displacement is 40 m."),
            d("phy9_motion_ball_thrown_up", "A Ball Thrown Straight Up", "The ball slows down as it rises and speeds up as it falls. The two paths are drawn side by side only to keep them clear.")],
        "sci9_ch4_t2_c2": [d("phy9_motion_swimming_pool", "Lengths of a Swimming Pool", "A swimmer who goes to the far end and back covers 50 m. The displacement is zero, so the average velocity is zero.")],
        "sci9_ch4_t2_c3": [d("phy9_motion_bus_acceleration", "Speeding Up and Slowing Down", "In equal times, a bus that speeds up covers more distance each time. A bus that slows down covers less each time.")],
        "sci9_ch4_t5_c1": [
            d("phy9_motion_in_a_plane", "Motion in Two Dimensions", "A car on a curved road, a kicked ball and a satellite in orbit all move in two dimensions."),
            d("phy9_motion_track_shapes", "From Straight Sides to a Circle", "The runner changes direction at each corner. On a circular track, the direction of velocity changes all the time."),
            d("phy9_motion_merry_go_round", "Riding a Merry-Go-Round", "The velocity of the child points along the circle and keeps changing direction. The acceleration points to the centre.")],
        // Class 9 Science, chapter 5: Exploring Mixtures and their Separation
        "sci9_ch5_t1_c1": [d("chem9_mix_uniform_solution", "Inside a Uniform Solution", "The solute particles are spread evenly between the water molecules, so every part of the solution is the same.")],
        "sci9_ch5_t2_c1": [
            d("chem9_mix_saline_bottle", "Reading a Saline Label", "0.9% w/v means 0.9 g of sodium chloride in every 100 mL of solution. A 500 mL bottle holds 4.5 g."),
            d("chem9_mix_product_labels", "Composition on Product Labels", "Labels tell you how much of each substance is present. This vinegar is 4% acetic acid, and the rest is mostly water.")],
        "sci9_ch5_t2_c2": [d("chem9_mix_solubility_graph", "Solubility and Temperature", "Much more potassium nitrate dissolves as water gets hotter. The solubility of common salt hardly changes.")],
        "sci9_ch5_t3_c1": [
            d("chem9_mix_salt_from_sea", "Salt From Seawater", "Seawater is pumped into shallow pans. The Sun dries up the water until the solution is saturated and salt crystals form."),
            d("chem9_mix_natural_crystals", "Crystals in Nature", "Crystals can grow slowly in caves and rocks. Quartz crystals have flat faces and sharp edges."),
            d("chem9_mix_crystal_on_thread", "Growing Crystals on a Thread", "A saturated copper sulfate solution is left undisturbed to cool. Crystals form on the thread and slowly grow."),
            d("chem9_mix_crystal_shapes", "Three Kinds of Crystals", "Ice, sugar and alum crystals each have their own regular shape, because their particles are arranged in a pattern.")],
        "sci9_ch5_t3_c2": [
            d("chem9_mix_distillation_steps", "How Distillation Works", "Heating turns the liquid into vapour. Cooling turns the vapour back into liquid, which is collected as the distillate."),
            d("chem9_mix_lab_distillation", "Distillation in the Laboratory", "Vapour from the flask turns back into liquid inside the cooled condenser. Cold water enters at the lower end and leaves at the upper end."),
            d("chem9_mix_deg_bhapka", "The Deg-Bhapka Method", "Flowers are heated with water in the deg. The scented vapour travels through the chonga and condenses in the cooled bhapka."),
            d("chem9_mix_fractionating_column", "Fractional Distillation of Crude Oil", "Substances with low boiling points rise to the top of the column. Those with high boiling points are collected lower down.")],
        "sci9_ch5_t3_c3": [d("chem9_mix_paper_chromatography", "Separating the Dyes in Ink", "The ink spot starts above the solvent. As the solvent rises up the paper, it carries each dye a different distance.")],
        "sci9_ch5_t4_c1": [d("chem9_mix_separating_funnel", "Using a Separating Funnel", "Mustard oil floats on water because it is less dense. Opening the stopcock lets the water drain out first.")],
        "sci9_ch5_t4_c2": [d("chem9_mix_camphor_sublimation", "Separating Camphor From Sand", "Heated camphor turns straight into vapour. It turns solid again on the cool funnel, and the sand stays in the dish.")],
        "sci9_ch5_t4_c4": [d("chem9_mix_muddy_water", "A Suspension of Muddy Water", "The particles are large enough to see and are not spread evenly. The heavier ones settle at the bottom.")],
        "sci9_ch5_t4_c5": [
            d("chem9_mix_blood_centrifuged", "Blood Before and After Spinning", "Spinning pushes the heavier red blood cells to the bottom. Plasma stays on top, with a thin layer of white cells and platelets between."),
            d("chem9_mix_paperfuge", "A Hand-Powered Paperfuge", "Pulling the strings spins the disc very fast, so a small blood sample can be separated without electricity."),
            d("chem9_mix_centrifuge_top", "A Centrifuge From Above", "As the tubes spin, the denser particles collect at the outer end of each tube and the clear liquid stays nearer the centre.")],
        "sci9_ch5_t4_c6": [d("chem9_mix_alum_coagulation", "Cleaning Muddy Water With Alum", "Alum makes the fine mud particles stick together in clumps. The clumps are heavy, so they settle and leave clear water.")],
        "sci9_ch5_t4_c7": [d("chem9_mix_solution_suspension_colloid", "Solution, Suspension and Colloid", "A solution is clear and a suspension settles. A colloid looks cloudy, and its particles do not settle.")],
        "sci9_ch5_t4_c8": [
            d("chem9_mix_tyndall_beakers", "Light Through Three Mixtures", "The beam cannot be seen inside the true solution. The colloid and the suspension scatter light, so the beam shows."),
            d("chem9_mix_stadium_lights", "Tyndall Effect in a Stadium", "Tiny particles of mist and dust in the air scatter the floodlights, so the beams can be seen.")],
        // Class 9 Science, chapter 6: How Forces Affect Motion
        "sci9_ch6_t1_c1": [
            d("phy9_force_effects_of_force", "What a Force Can Do", "A force can change how a ball moves, squash a sponge out of shape, or swing a door open."),
            d("phy9_force_slingshot", "Stretching a Slingshot", "The hand pulls the band back and stretches it. The band pulls the other way, back towards the frame."),
            d("phy9_force_steering_wheel", "Two Forces That Turn a Wheel", "One hand pushes up and the other pulls down. The forces are equal and opposite, but together they turn the wheel.")],
        "sci9_ch6_t1_c2": [
            d("phy9_force_pushing_a_car", "Two Pushes, One Direction", "Both people push the same way, so their forces add up. The net force is F1 + F2 in the direction of the push."),
            d("phy9_force_opposite_forces", "Forces in Opposite Directions", "Friction acts against the push on the block. On the floating ball, the upward buoyant force balances gravity."),
            d("phy9_force_robot_tug_of_war", "A Balanced Tug of War", "If both robots pull equally hard, the net force on the rope is zero and it does not move."),
            d("phy9_force_lifting_a_bag", "Holding Up a Heavy Bag", "The lifting force acts upwards and the weight acts downwards. When the bag is held still, the two are balanced.")],
        "sci9_ch6_t2_c1": [
            d("phy9_force_four_forces", "Four Forces on a Pushed Box", "Gravity and the normal force balance each other. Friction acts opposite to the applied force."),
            d("phy9_force_shopping_trolley", "Pushing a Loaded Trolley", "Friction acts against the motion of the trolley. It speeds up only when the push is larger than the friction.")],
        "sci9_ch6_t2_c2": [
            d("phy9_force_block_spring_balance", "Measuring Friction", "Pull the block at a steady speed. The reading on the spring balance is then equal to the force of friction."),
            d("phy9_force_sliding_coins", "Coins Sliding on a Table", "After the coins leave the rubber band, friction acts against their motion and slows them down until they stop.")],
        "sci9_ch6_t3_c2": [
            d("phy9_force_graphs_at_rest", "Graphs for an Object at Rest", "With no net force, an object at rest stays at rest. Its position does not change and its velocity stays zero."),
            d("phy9_force_graphs_constant_velocity", "Graphs for Constant Velocity", "With no net force, a moving object keeps the same velocity. Its position changes by equal amounts in equal times.")],
        "sci9_ch6_t4_c1": [d("phy9_force_cart_and_pulley", "Testing the Second Law", "The weight of the hanging cup pulls the cart. Adding more weight to the cup gives the cart a larger acceleration.")],
        "sci9_ch6_t4_c2": [
            d("phy9_force_weighing_a_rock", "Weighing With a Spring Balance", "Gravity pulls the rock down and the spring pulls it up. When the rock is still, the two forces are equal."),
            d("phy9_force_falling_apple", "A Falling Apple", "Once the stem breaks, gravity pulls the apple down and it falls faster and faster.")],
        "sci9_ch6_t4_c3": [
            d("phy9_force_cricket_catch", "Catching a Fast Ball", "Pulling the hands back gives the ball more time to stop. A smaller force is then needed, so the catch hurts less."),
            d("phy9_force_airbag", "How an Airbag Protects", "The airbag gives the body more time to stop. A longer stopping time means a smaller force on the head and chest.")],
        "sci9_ch6_t5_c1": [
            d("phy9_force_kicking_a_ball", "Forces in a Kick", "The foot pushes the ball forward. The ball pushes the foot back with an equal force."),
            d("phy9_force_push_on_desk", "Pushing Against a Desk", "When the student pushes the desk, the desk pushes back equally hard. A chair with wheels rolls backwards."),
            d("phy9_force_linked_balances", "Two Linked Spring Balances", "Each balance pulls the other with the same force, so both show the same reading.")],
        "sci9_ch6_t5_c2": [
            d("phy9_force_bicycle", "Friction Moves a Bicycle", "The back tyre pushes the ground backwards. Friction from the ground pushes the bicycle forward."),
            d("phy9_force_walking_shoe", "Friction in Every Step", "The foot pushes the ground backwards. Friction from the ground pushes the foot forward."),
            d("phy9_force_rock_climber", "Friction Helps a Climber", "Friction and a firm grip hold the climber up against the pull of gravity.")],
        "sci9_ch6_t5_c3": [
            d("phy9_force_canoe", "Paddling a Canoe", "The paddle pushes the water backwards. The water pushes the paddle forward, and the canoe moves with it."),
            d("phy9_force_balloon_on_string", "A Balloon on a String", "Air rushes out one way and pushes the balloon the other way along the string."),
            d("phy9_force_rocket_launch", "How a Rocket Lifts Off", "The engines push hot gas downwards and the gas pushes the rocket up. It lifts off when this push is larger than its weight.")],
        "sci9_ch6_t5_c4": [
            d("phy9_force_magnet_carts", "Magnets Pulling Each Other", "A north pole and a south pole attract. Each magnet pulls the other with an equal force, without touching."),
            d("phy9_force_charged_balloons", "Charged Balloons Push Apart", "Both balloons carry the same kind of charge. They push each other away with equal and opposite forces.")],
        "sci9_ch6_t6_c1": [
            d("phy9_force_two_boxes", "Two Boxes Joined by a String", "F pulls the whole system. The tension T acts inside the system, so it does not change the motion of the two boxes together."),
            d("phy9_force_external_forces", "External Forces on a System", "Only forces from outside count. The normal force balances gravity, so F alone gives the acceleration.")],
        // Chapter 1: Chemical Reactions and Equations
        "sci10_ch1_t1_c1": [d("chem_rxn_hydrogen_apparatus", "Zinc and Dilute Acid", "Zinc granules in dilute sulphuric acid give off hydrogen gas, and the flask changes in temperature. A gas forming and a change in temperature show that a chemical reaction has taken place.")],
        "sci10_ch1_t3_c1": [d("chem_rxn_slaked_lime_formation", "Slaked Lime Formation", "Calcium oxide (quick lime) reacts vigorously with water to give calcium hydroxide (slaked lime), releasing a large amount of heat. Two substances combine into one product.")],
        "sci10_ch1_t5_c1": [d("chem_rxn_lead_nitrate_decomposition", "Heating Lead Nitrate", "Heating lead nitrate powder in a boiling tube gives off brown fumes of nitrogen dioxide, a thermal decomposition.")],
        "sci10_ch1_t5_c2": [
            d("chem_rxn_electrolysis_water", "Electrolysis of Water", "Passing current through acidified water gives gas at both electrodes, with twice as much hydrogen at the cathode as oxygen at the anode."),
            d("chem_rxn_silver_chloride_sunlight", "Silver Chloride in Sunlight", "White silver chloride turns grey in sunlight as light decomposes it into silver and chlorine.")],
        "sci10_ch1_t6_c1": [
            d("chem_rxn_iron_copper_sulphate_setup", "Iron Nails in Copper Sulphate", "Iron nails are dipped in blue copper sulphate solution for about 20 minutes."),
            d("chem_rxn_iron_copper_sulphate_result", "Nails and Solutions Compared", "The nails turn brownish and the blue colour of the solution fades: iron has displaced copper from its solution.")],
        "sci10_ch1_t7_c1": [d("chem_rxn_barium_sulphate_precipitation", "Barium Sulphate Precipitate", "Mixing sodium sulphate and barium chloride solutions gives a white precipitate of barium sulphate, a double displacement reaction.")],
        "sci10_ch1_t8_c1": [d("chem_rxn_copper_oxidation", "Oxidation of Copper", "Heated copper powder gains oxygen and gets a black coating of copper(II) oxide.")],

        // Chapter 2: Acids, Bases and Salts
        "sci10_ch2_t2_c1": [d("chem_acid_zinc_hydrogen_test", "Zinc with Dilute Sulphuric Acid", "The hydrogen gas given off is passed through soap solution, and a flame near a gas-filled bubble shows that it burns.")],
        "sci10_ch2_t2_c2": [d("chem_acid_carbonate_co2_test", "Carbon Dioxide Through Lime Water", "The gas from a carbonate and an acid is passed through lime water, which gives a white precipitate.")],
        "sci10_ch2_t3_c2": [d("chem_acid_circuit_conductivity", "An Acid Solution Conducts Electricity", "The bulb glows with an acid solution because ions carry the current, but not with glucose or alcohol solutions.")],
        "sci10_ch2_t3_c3": [d("chem_acid_hcl_gas_litmus_test", "Preparation of HCl Gas", "Dry HCl gas does not change dry litmus paper; the colour changes only with moisture, because hydrogen ions form only in the presence of water.")],
        "sci10_ch2_t4_c1": [d("chem_acid_corrosive_warning_sign", "Corrosive Warning Sign", "The warning sign on containers of concentrated acids and bases, because dissolving them in water is highly exothermic.")],
        "sci10_ch2_t5_c1": [
            d("chem_acid_ph_scale_trends", "Variation of pH", "pH changes with the concentration of H+(aq) and OH-(aq) ions: from 0, very acidic, through 7, neutral, to 14, very alkaline."),
            d("chem_acid_ph_substances_infographic", "pH of Common Substances", "The approximate pH of some everyday substances; the colours are only a rough guide.")],
        "sci10_ch2_t7_c2": [d("chem_salt_chlor_alkali_process", "Products of the Chlor-alkali Process", "Electrolysis of brine gives chlorine at the anode, hydrogen at the cathode and sodium hydroxide solution near the cathode.")],
        "sci10_ch2_t8_c1": [d("chem_salt_water_crystallisation", "Removing Water of Crystallisation", "Heating blue copper sulphate crystals removes their water of crystallisation and the salt turns white.")],

        // Chapter 3: Metals and Non-metals
        "sci10_ch3_t1_c2": [
            d("chem_metal_heat_conduction", "Metals Conduct Heat", "A heated metal rod conducts the heat along its length, which melts the wax so the pins fall off."),
            d("chem_metal_electrical_conductivity", "Metals Conduct Electricity", "A metal placed between the terminals completes the circuit, so the bulb glows.")],
        "sci10_ch3_t3_c1": [d("chem_metal_action_of_steam", "Action of Steam on a Metal", "Hot magnesium reacts with steam to form magnesium oxide and hydrogen, which collects in the gas syringe.")],
        "sci10_ch3_t5_c1": [d("chem_metal_reactivity_displacement_test", "Reaction of Metals with Salt Solutions", "Zinc displaces copper from copper sulphate solution, so zinc is the more reactive of the two.")],
        "sci10_ch3_t7_c1": [
            d("chem_metal_ionic_salt_heating_spatula", "Heating a Salt Sample", "Ionic compounds are heated directly on a spatula to see whether they melt: they have high melting points."),
            d("chem_metal_ionic_solution_conductivity", "Conductivity of a Salt Solution", "A solution of an ionic compound in water conducts electricity because it contains ions that move to the electrodes.")],
        "sci10_ch3_t9_c1": [d("chem_metal_electrolytic_refining_copper", "Electrolytic Refining of Copper", "The anode is impure copper, the cathode a strip of pure copper and the electrolyte acidified copper sulphate; pure copper deposits on the cathode.")],
        "sci10_ch3_t10_c1": [d("chem_metal_iron_rusting_conditions", "Conditions for Rusting", "The bolt rusts in jar 1 with air and water, but not in jar 2 (no dissolved air) or jar 3 (dry air).")],

        // Chapter 4: Carbon and its Compounds
        "sci10_ch4_t1_c2": [
            d("chem_carbon_h2_molecule", "A Molecule of Hydrogen", "Two hydrogen atoms share their electrons to form H2."),
            d("chem_carbon_h2_single_bond", "Single Bond Between Two Hydrogen Atoms", "The shared pair of electrons is a single covalent bond, shown as a line."),
            d("chem_carbon_o2_double_bond", "Double Bond Between Two Oxygen Atoms", "Each oxygen atom shares two electrons, giving two shared pairs and a double bond."),
            d("chem_carbon_n2_triple_bond", "Triple Bond Between Two Nitrogen Atoms", "Each nitrogen atom contributes three electrons, giving three shared pairs and a triple bond."),
            d("chem_carbon_methane_dot_structure", "Electron Dot Structure of Methane", "Carbon shares its four valence electrons with four hydrogen atoms in CH4.")],
        "sci10_ch4_t4_c1": [
            d("chem_carbon_ethane_dot_structure", "Electron Dot Structure of Ethane", "In ethane, C2H6, all the valencies are satisfied by single bonds, so it is saturated."),
            d("chem_carbon_ethene_lewis_structure", "Structure of Ethene", "In ethene, C2H4, a double bond between the two carbons satisfies the valencies, so it is unsaturated.")],
        "sci10_ch4_t9_c2": [d("chem_carbon_ester_formation_apparatus", "Formation of an Ester", "Ethanol and ethanoic (acetic) acid with concentrated sulphuric acid are warmed in a water bath, giving a sweet-smelling ester.")],
        "sci10_ch4_t11_c1": [d("chem_carbon_micelle_formation", "Formation of Micelles", "Soap molecules gather around an oil droplet with their carbon-chain tails inside and ionic ends facing the water.")],

        // Chapter 5: Life Processes
        "sci10_ch5_t2_c2": [
            d("bio_life_leaf_cross_section", "Cross-section of a Leaf", "Some cells contain green dots, the chloroplasts, which hold chlorophyll."),
            d("bio_life_variegated_leaf_starch_test", "Variegated Leaf Starch Test", "After the iodine test only the green areas of the leaf show starch, so chlorophyll is needed for photosynthesis.")],
        "sci10_ch5_t2_c4": [
            d("bio_life_stomata_open_closed", "Open and Closed Stomatal Pore", "Guard cells swell with water to open the pore and shrink to close it."),
            d("bio_life_bell_jar_co2_experiment", "Is Carbon Dioxide Needed?", "One plant has potassium hydroxide, which absorbs carbon dioxide, beside it; the other does not. Comparing the starch in their leaves shows the need for carbon dioxide.")],
        "sci10_ch5_t3_c2": [d("bio_life_nutrition_amoeba", "Nutrition in Amoeba", "Temporary finger-like extensions fuse over a food particle to form a food-vacuole, where digestion takes place.")],
        "sci10_ch5_t4_c1": [d("bio_life_human_alimentary_canal", "Human Alimentary Canal", "A long tube from the mouth to the anus whose regions are specialised for different functions.")],
        "sci10_ch5_t5_c1": [d("bio_life_limewater_exhaled_air_test", "Lime Water and Exhaled Air", "Air passed into lime water with a syringe (pichkari) is compared with air breathed out into it, to compare how much carbon dioxide each has.")],
        "sci10_ch5_t6_c2": [d("bio_life_human_respiratory_system", "Human Respiratory System", "Air passes from the nostrils through the throat into the lungs, which end in alveoli where gases are exchanged.")],
        "sci10_ch5_t7_c2": [
            d("bio_life_human_heart_cross_section", "Sectional View of the Human Heart", "The heart has a left and a right atrium and ventricle, kept apart so that oxygen-rich and carbon dioxide-rich blood do not mix."),
            d("bio_life_double_circulation_scheme", "Transport of Oxygen and Carbon Dioxide", "Blood passes through the heart twice in each cycle: once on its way to the lungs and once on its way to the body.")],
        "sci10_ch5_t8_c2": [d("bio_life_transpiration_water_movement", "Water Movement in a Tree", "Evaporation from the leaves pulls water up the xylem from the roots, and this loss of water vapour is transpiration.")],
        "sci10_ch5_t9_c1": [d("bio_life_human_urinary_system", "Human Excretory System", "A pair of kidneys, a pair of ureters, a urinary bladder and a urethra.")],
        "sci10_ch5_t9_c2": [d("bio_life_nephron_structure", "Structure of a Nephron", "A capillary cluster with the cup-shaped Bowman's capsule of a coiled tube; useful substances are re-absorbed as the filtrate flows along the tube.")],
    ]
}
