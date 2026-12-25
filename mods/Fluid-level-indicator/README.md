# Fluid-level-indicator

Fluid level indicator with a numerical display that changes color based on how full the fluid system is.

There are straight and cross-pipe indicators, with steel versions in supported configurations.

## Features and modes of operation

Open an indicator to select the target fill level. The number always shows the current percentage, not the target. Copy settings to another indicator to use the same target. Cloning and blueprint tags also carry the selected mode.
**High-ideal**: 100% will be green, gradually goes through yellow to red when it reaches 0%. For systems you want to keep at 100% at all times.
**Mid-ideal**: 50% will be green, gradually goes through yellow to red at 0% and 100%.
**Low-ideal**: 0% will be green, and 100% will be red. This is for liquids you want to keep at 0%.


## Installation

Install from Factorio directly or copy these files under the mod directory.

## Screenshots

<img src="https://assets-mod.factorio.com/assets/4a43cbb38504d61f3d9e567c467a9c8bb43c6432.png" alt="Fluid level mode" width="450" />
<img src="https://assets-mod.factorio.com/assets/d0ae91816f7cfbe3d094e275ab1a1fe8005b935a.png" alt="Fluid level mode" width="450" />
<img src="https://assets-mod.factorio.com/assets/bd6e59b7c806c975a0b1fb523a127f13d72237c5.png" alt="Fluid level mode" width="450" />

## Paranoidal (локальный форк)

Изменения сборки Paranoidal по отношению к исходному моду; подробности — `changelog.txt`, версия 0.9.9.

- В `on_nth_tick` обрабатывается не больше заданного числа индикаторов. Очередь общая для всех поверхностей. Например, при 120 индикаторах, лимите 50 и интервале 10 тиков полный обход занимает до 30 тиков, если состав сети не меняется и в игре есть игроки.
- Для процента используются `get_fluid_count()` и вместимость самого индикатора `get_fluid_capacity(1)`. Цвет соответствует округлённому числу. Если пропала часть табло, его отрисовка создаётся заново.
- После удаления объекта запись снимает `on_object_destroyed`, а не событие попытки сноса. На старых локальных сохранениях предусмотрено построение очереди с прежними целями из `storage.flitype`.
- Окно привязано к игроку и открытому индикатору. Цель общая для всех, кто смотрит на это табло. Клон и вставка настроек между индикаторами переносят цель. В чертеже для неё используется отдельный тег `fluid-level-indicator-mode`; без тега вставка поверх готового индикатора не сбрасывает цель.
