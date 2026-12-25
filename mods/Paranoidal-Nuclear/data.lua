require('prototypes.gallery')
require('prototypes.donor-art')
if mods.angelspetrochem and mods.bobpower then require('prototypes.helion') end
local icon='__Paranoidal-Nuclear__/graphics/i-console.png'
data:extend{
  {type='custom-input',name='pnuc-open',key_sequence='CONTROL + SHIFT + N',consuming='none'},
  {type='shortcut',name='pnuc-open',action='lua',associated_control_input='pnuc-open',icon=icon,icon_size=64,
    small_icon=icon,small_icon_size=64,localised_name={'pnuc-zone.title'}},
  {type='custom-input',name='pnuc-gallery-interact',key_sequence='',linked_game_control='open-gui',consuming='none'},
  -- Deliberately independent of Mine: a gallery observer must never get mining permission.
  {type='custom-input',name='pnuc-pool-remove',key_sequence='mouse-button-2',consuming='none'}
}
