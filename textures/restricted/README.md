# Inspection ward texture sources

Created with the built-in `image_gen` tool for the Restricted Terminal revamp.
These original texture source images were uploaded and applied after the creator's
request to expand the room materials. The models also use existing Poly Haven
materials for plaster, timber, concrete, brick and industrial metal.

| Source | Roblox asset | MaterialVariant |
| --- | --- | --- |
| inspection_porcelain.png | 117850360968080 | InspectionPorcelain / CeramicTiles |
| inspection_enamel.png | 92957006374256 | InspectionEnamel / SmoothPlastic |
| inspection_rubber.png | 83309347025903 | InspectionRubber / Rubber |

The material instances are saved in `src/models/restricted-materials.rbxm`.

The Pollinations trial was rejected because it included a watermark and baked
lighting. Roblox's material generator returned an internal error. Neither trial
is used by the room models.

## Final prompt set

### inspection_porcelain.png

A square seamless tileable PBR base color texture swatch ONLY, flat orthographic surface, no scene, no objects, no perspective. Old ivory white square porcelain tiles for an abandoned airport security inspection ward. A regular small square grid of fine cool grey grout; restrained hairline cracks and light ingrained dirt along the grout; neutral even off-white ceramic. Tile across both edges perfectly. Entire image uniformly lit with absolutely NO shadows, NO highlights, NO gradient or vignette. No text, numbers, logo, watermark, border or labels. Professional realistic game environment diffuse/albedo map, 1024 square.

### inspection_enamel.png

A square seamless tileable PBR base color texture swatch ONLY, flat orthographic surface, no scene, no objects, no perspective. Desaturated pale mint green enamel paint over steel for an abandoned airport inspection ward, fine restrained brushed finish, shallow scratches and occasional tiny paint chips exposing dark grey steel, calm muted mint surface, no large panel seams. Seamlessly repeats on both edges. Absolutely uniform flat diffuse lighting, NO shadows, NO specular highlights, NO gradients or vignette. No writing, logos, watermark, labels or border. Realistic game environment material albedo map, 1024 square.

### inspection_rubber.png

A square seamless tileable PBR base color texture swatch ONLY, flat orthographic surface, no scene, no objects or perspective. Dark graphite charcoal industrial anti-static rubber floor, dense tiny regular raised coin stud pattern, subtle dry grey shoe scuffs, realistic used airport inspection-room flooring. Coin size small and uniform, subdued dark charcoal tones. Seamlessly repeat across both edges. Uniform flat diffuse light without directional shadows or highlights; no gradient or vignette. No text, numbers, logo, watermark, border or labels. Professional game diffuse texture map, 1024 square.
