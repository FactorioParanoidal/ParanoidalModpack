angelsmods.functions.make_void("clowns-water-radioactive-waste", "water")
-- Both first-grade recipes own their isotope roll at registration.
-- Keep the existing roll on the mixed-oxide byproduct; change only its name.
local grades = require("prototypes.nuclear.grades")
clowns.functions.replace_ing("angels-advanced-mixed-oxide-reprocessing", "uranium-235", grades[2].item, "res")