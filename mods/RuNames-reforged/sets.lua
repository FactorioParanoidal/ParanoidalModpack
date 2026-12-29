-- Наборы имён: порядок здесь задаёт порядок галочек в настройках карты.
-- module — файл со списками по типам сущностей; backer — встроенные имена спонсоров Factorio.
-- uniform — только строки равного веса во всех списках набора.
-- При добавлении взвешенных вариантов убрать этот флаг.
return {
  {id = "classic", module = "names.classic", default = true, uniform = true},
  {id = "geo", module = "names.geo", default = true, uniform = true},
  {id = "science", module = "names.science", default = true},
  {id = "space", module = "names.space", default = true},
  {id = "rail", module = "names.rail", default = true},
  {id = "nature", module = "names.nature", default = true},
  {id = "folk", module = "names.folk", default = true},
  {id = "books", module = "names.books", default = true},
  {id = "ussr", module = "names.ussr", default = true},
  {id = "bnl", module = "names.bnl", default = true},
  {id = "fire", module = "names.fire", default = true},
  {id = "backer", backer = true, default = false},
}
