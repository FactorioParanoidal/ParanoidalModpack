-- One vessel, one set of actuators and one shared hall, even in multiplayer.
data:extend{{
  type='string-setting',name='pnuc-helion-torus',setting_type='runtime-global',
  default_value='standard',order='a[helion]-a[torus]',
  allowed_values={'standard','beat','stellarator','heart','lens','storm','corona'}
}}
