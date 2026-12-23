-- Layer-only compatibility requests are resolved by the same component pass as the
-- startup lists. Do not edit a single mask after upgrade compatibility was decided.
return {
    ['realistic-reactor-interface'] = {kind = 'constant-combinator', layer = 'player'}
}
