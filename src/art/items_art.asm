; Blockcraft ASM - 16x16 item icons (item_tiles, tile = item id - 256).
; Owner: P06 ART-ITEMS. The pictures are Blockcraft's own built-in item
; sprites (the web game), copied texel for texel; the leather ("cloth") armour
; already carries its dye colour and its overlay. GENERATED once by a converter
; that is not part of the project.
;
; A picture is 16 rows of 16 characters; each character is looked up in the
; item's palette. '.' = see-through (texel 0).
%include "common.inc"

global item_tiles, items_art_init

%define IA_MISSING 0x00FF00FF            ; a letter without a colour (tests)

%macro IA_PAL 2-*                        ; palette entries: letter, 0x00RRGGBB
  %rep %0 / 2
    dd ((%1) << 24) | (%2)
    %rotate 2
  %endrep
%endmacro

%macro IA_END_ART 1                      ; check the picture is 16 x 16
%if ($ - %1) != 256
    %error picture %1 is not 16 x 16
%endif
%endmacro

%macro IA_ICON 3                         ; item id, picture, palette
%if ($ - ia_icons) != ((%1) - I_FIRST) * 16
    %error icon row %1 is out of order
%endif
    dq %2, %3
%endmacro

section .rdata align=16

; ---------------------------------------------------------------- pictures
ia_art_iron_shovel:
    db "................"
    db "................"
    db "...........aaa.."
    db "..........abbca."
    db ".........abbcda."
    db "........abedeea."
    db ".........adefa.."
    db "........ggaea..."
    db ".......ghi.a...."
    db "......gji......."
    db ".....ghi........"
    db "....gji........."
    db "...ghi.........."
    db "..gji..........."
    db "..gi............"
    db "................"
    IA_END_ART ia_art_iron_shovel

ia_art_iron_pick:
    db "................"
    db "................"
    db "......aaaaa....."
    db ".....abbcdcaeef."
    db "......aaaacbgf.."
    db "..........ehda.."
    db ".........egadda."
    db "........eif.ada."
    db ".......egf..ada."
    db "......eif...ada."
    db ".....egf....aha."
    db "....eif......a.."
    db "...egf.........."
    db "..eif..........."
    db "..ef............"
    db "................"
    IA_END_ART ia_art_iron_pick

ia_art_iron_axe:
    db "................"
    db ".........aa....."
    db "........abca...."
    db ".......abcca...."
    db "......abbcdeef.."
    db "......abcdgda..."
    db ".......aaegdha.."
    db "........eiadha.."
    db ".......ejf.aa..."
    db "......eif......."
    db ".....ejf........"
    db "....eif........."
    db "...ejf.........."
    db "..eif..........."
    db "..ef............"
    db "................"
    IA_END_ART ia_art_iron_axe

ia_art_flint_steel:
    db "................"
    db "....aa.........."
    db "...abba........."
    db "..abbcba........"
    db "..abc.ca........"
    db "..adc..........."
    db "..abc..........."
    db "..abc.ca...e...."
    db "..abdcba..ebe..."
    db "...abba..ebfge.."
    db "....aa..ebfgfe.."
    db ".......effgffge."
    db ".......efgffgfe."
    db ".......egffgffe."
    db "........eeeeee.."
    db "................"
    IA_END_ART ia_art_flint_steel

ia_art_apple:
    db "................"
    db "..........ab...."
    db "........cdefb..."
    db ".......cgffhi..."
    db ".....jklmnoi...."
    db "...jjpqrmpqsk..."
    db "..jppptuvpppqk.."
    db "..jppwpppppqtx.."
    db ".jppwqqppppqtqk."
    db ".jppwqqqqqqttty."
    db ".kqqqqqqqqtttty."
    db "..kqpttttqttty.."
    db "...spqtttttty..."
    db "...kqttyxqtty..."
    db "....kyy..kyy...."
    db "................"
    IA_END_ART ia_art_apple

ia_art_bow:
    db "................"
    db "...........aabb."
    db "........aaaccaa."
    db "......aacccbbbb."
    db ".....ddcbbb..e.."
    db "....dffbb...e..."
    db "...adfb....e...."
    db "...acb....e....."
    db "..acbb...e......"
    db "..acb...e......."
    db "..acb..e........"
    db ".acb..e........."
    db ".acb.e.........."
    db ".babe..........."
    db ".bab............"
    db "................"
    IA_END_ART ia_art_bow

ia_art_arrow:
    db "................"
    db "............aa.."
    db "..........aabcd."
    db ".........abbced."
    db "..........dced.."
    db ".........fgded.."
    db "........fgh.d..."
    db ".......fgh......"
    db "......fgh......."
    db ".....fgh........"
    db "...ffgh........."
    db "..fijh.........."
    db ".fijjh.........."
    db "..hjh..........."
    db "...h............"
    db "................"
    IA_END_ART ia_art_arrow

ia_art_coal:
    db "................"
    db "................"
    db "................"
    db "......aab......."
    db ".....accdbe....."
    db "....accddffb...."
    db "...acdddfffdb..."
    db "..acddffgfghi..."
    db "..bdfffffffhhi.."
    db "..efffgfffhhhi.."
    db "...efffffhhhi..."
    db "....eefhhhhi...."
    db "......eiiii....."
    db "................"
    db "................"
    db "................"
    IA_END_ART ia_art_coal

ia_art_diamond:
    db "................"
    db "....abbaccdd...."
    db "...aeffegghhd..."
    db "..aeeggghhhiij.."
    db ".aefggghhhiiikl."
    db ".aegggghhhhiikl."
    db "..cggghhhhiikl.."
    db "..cgghhhhiikkl.."
    db "...dhhhiiikkl..."
    db "....dhhiikkl...."
    db "....jiikkmmn...."
    db ".....lkkmmn....."
    db "......nmmn......"
    db ".......nn......."
    db "................"
    db "................"
    IA_END_ART ia_art_diamond

ia_art_iron_ingot:
    db "................"
    db "................"
    db "................"
    db ".....aaaaaaaaa.."
    db "....abbbbbbbbba."
    db "...abccccccccde."
    db "..abccccccccdde."
    db ".abccccccccddde."
    db ".fcggggggggdde.."
    db ".fcggggggggde..."
    db ".eddddddddde...."
    db "..eeeeeeeee....."
    db "................"
    db "................"
    db "................"
    db "................"
    IA_END_ART ia_art_iron_ingot

ia_art_iron_sword:
    db ".............aa."
    db "............abca"
    db "...........abcda"
    db "..........abbda."
    db ".........abcda.."
    db "........abeda..."
    db "...a...abcda...."
    db "..aea.abeda....."
    db "...aeabcda......"
    db "...aeacda......."
    db "....feaa........"
    db "...ghfeea......."
    db "..ghf.aaea......"
    db ".fgf....a......."
    db "aef............."
    db ".a.............."
    IA_END_ART ia_art_iron_sword

ia_art_stone_sword:
    db ".............aa."
    db "............abca"
    db "...........abcda"
    db "..........abbda."
    db ".........abcda.."
    db "........abeda..."
    db "...a...abcda...."
    db "..afa.abeda....."
    db "...afabcda......"
    db "...afacda......."
    db "....gfaa........"
    db "...higffa......."
    db "..hig.aafa......"
    db ".ghg....a......."
    db "afg............."
    db ".a.............."
    IA_END_ART ia_art_stone_sword

ia_art_stone_shovel:
    db "................"
    db "................"
    db "...........aaa.."
    db "..........abbca."
    db ".........abbcda."
    db "........abedefa."
    db ".........adeea.."
    db "........ggafa..."
    db ".......ghi.a...."
    db "......gji......."
    db ".....ghi........"
    db "....gji........."
    db "...ghi.........."
    db "..gji..........."
    db "..gi............"
    db "................"
    IA_END_ART ia_art_stone_shovel

ia_art_stone_pick:
    db "................"
    db "................"
    db "......aaaaa....."
    db ".....abbcdcaeef."
    db "......aaaacbgf.."
    db "..........ehia.."
    db ".........egadia."
    db "........ejf.aia."
    db ".......egf..ada."
    db "......ejf...aia."
    db ".....egf....aha."
    db "....ejf......a.."
    db "...egf.........."
    db "..ejf..........."
    db "..ef............"
    db "................"
    IA_END_ART ia_art_stone_pick

ia_art_stone_axe:
    db "................"
    db ".........aa....."
    db "........abca...."
    db ".......abcca...."
    db "......abbcdeef.."
    db "......abcdgha..."
    db ".......aaegdda.."
    db "........eiahda.."
    db ".......ejf.aa..."
    db "......eif......."
    db ".....ejf........"
    db "....eif........."
    db "...ejf.........."
    db "..eif..........."
    db "..ef............"
    db "................"
    IA_END_ART ia_art_stone_axe

ia_art_stick:
    db "................"
    db "................"
    db ".............ab."
    db "............acb."
    db "...........acb.."
    db "..........acb..."
    db ".........acb...."
    db "........acb....."
    db ".......acb......"
    db "......acb......."
    db ".....acb........"
    db "....acb........."
    db "...acb.........."
    db "..ac............"
    db "................"
    db "................"
    IA_END_ART ia_art_stick

ia_art_bowl:
    db "................"
    db "................"
    db "................"
    db "....aaaaaabb...."
    db "..acddddddeefb.."
    db ".adggggggggggeb."
    db ".adhhhhhhhhhhij."
    db ".beekkkkkkkkiij."
    db "..beeeiiiiiiij.."
    db "..lmnmkmmhhkho.."
    db "...pnmkhhkhho..."
    db "....pmhhhkho...."
    db ".....loooqo....."
    db "................"
    db "................"
    db "................"
    IA_END_ART ia_art_bowl

ia_art_stew:
    db "................"
    db "................"
    db "................"
    db "....aaaaaabb...."
    db "..acddddddeefb.."
    db ".adgghiijggjgeb."
    db ".adkhhlhkmmkkno."
    db ".beephhpmqmmnno."
    db "..beeennnnnnno.."
    db "..rstsussvvuvw.."
    db "...xtsuvvuvvw..."
    db "....xsvvvuvw...."
    db ".....rwwwyw....."
    db "................"
    db "................"
    db "................"
    IA_END_ART ia_art_stew

ia_art_string:
    db "................"
    db "................"
    db "................"
    db "...........aa..."
    db "..........bcca.."
    db "..........a..b.."
    db "..........a.ac.."
    db "..........cac..."
    db "..........aca..."
    db ".........bc.cb.."
    db "........ac...a.."
    db "......aac..aac.."
    db "....abcc...cc..."
    db "..aacc.........."
    db "..cc............"
    db "................"
    IA_END_ART ia_art_string

ia_art_feather:
    db "................"
    db ".............a.."
    db "...........baca."
    db ".........bdeca.."
    db ".......bdefcgh.."
    db ".....bdeficfgh.."
    db "....befiicfgh..."
    db "...befiicfgh...."
    db "..befiichdh....."
    db "..beficfgh......"
    db "..befcgdh......."
    db "...bcah........."
    db "..aca..........."
    db ".aca............"
    db "..a............."
    db "................"
    IA_END_ART ia_art_feather

ia_art_sulphur:
    db "................"
    db "................"
    db ".......ab......."
    db "......acdab....."
    db ".....aceccdb...."
    db "....acccccedb..."
    db "...aacccdfggb..."
    db "..accecddddgdb.."
    db ".acccccddddfddb."
    db ".acdfdddedggggh."
    db ".bdgggfgggggggh."
    db "..bbdggggggghh.."
    db "....bhhhhhhh...."
    db "................"
    db "................"
    db "................"
    IA_END_ART ia_art_sulphur

ia_art_wood_hoe:
    db "................"
    db ".......aaa......"
    db "......abbcaa...."
    db ".......abcdeffg."
    db "........aaedhg.."
    db "..........fdia.."
    db ".........fhaa..."
    db "........fjg....."
    db ".......fhg......"
    db "......fjg......."
    db ".....fhg........"
    db "....fjg........."
    db "...fhg.........."
    db "..fjg..........."
    db "..fg............"
    db "................"
    IA_END_ART ia_art_wood_hoe

ia_art_stone_hoe:
    db "................"
    db ".......aaa......"
    db "......abbcaa...."
    db ".......abcdeffg."
    db "........aaedhg.."
    db "..........fida.."
    db ".........fhaa..."
    db "........fjg....."
    db ".......fhg......"
    db "......fjg......."
    db ".....fhg........"
    db "....fjg........."
    db "...fhg.........."
    db "..fjg..........."
    db "..fg............"
    db "................"
    IA_END_ART ia_art_stone_hoe

ia_art_seeds:
    db "................"
    db ".......ab......."
    db "..abc.adeb......"
    db ".adefcbefc......"
    db ".befghcfgh......"
    db "..bch..ch..ab..."
    db "...ab.....adeb.."
    db "..adeb...befgh.."
    db "..befc.abcbch..."
    db "..cfghadefc....."
    db "...ch.befghab..."
    db ".......bchadeb.."
    db "..........befgh."
    db "...........bch.."
    db "................"
    db "................"
    IA_END_ART ia_art_seeds

ia_art_wheat:
    db "................"
    db "........a......."
    db ".......aba...a.."
    db "......abcd.aaba."
    db "......aaeaabea.."
    db ".....abcabacfgh."
    db "......aeaacgaa.."
    db ".....abcbeaabba."
    db ".....feababaecd."
    db ".....ijjacecgd.."
    db "...iijjjefgdh..."
    db "..ijkkjif.h....."
    db ".lmikki........."
    db "..lmiji........."
    db "...l.i.........."
    db "................"
    IA_END_ART ia_art_wheat

ia_art_bread:
    db "................"
    db "................"
    db "........aaaaab.."
    db "......aacccccdb."
    db "....aacccccedfg."
    db "...accccecddefg."
    db "..acceccdedfhfg."
    db ".acccceddhffffg."
    db ".acccdhffffffg.."
    db ".accdffffffgg..."
    db ".bddfffffgg....."
    db "..bdfffgg......."
    db "...bggg........."
    db "................"
    db "................"
    db "................"
    IA_END_ART ia_art_bread

ia_art_cloth_helmet:
    db "................"
    db "................"
    db "................"
    db "....abbacccd...."
    db "...aeffeggghd..."
    db "..aefffijgghhd.."
    db "..bffffjkghhhd.."
    db "..cglglgglglhd.."
    db "..bfggmmmmghhd.."
    db "..bfgmmmmmmhhd.."
    db "..bfgmmmmmmhhd.."
    db "..cghmmmmmmhno.."
    db "..dhhdpppponno.."
    db "...dd......oo..."
    db "................"
    db "................"
    IA_END_ART ia_art_cloth_helmet

ia_art_cloth_chest:
    db "................"
    db "................"
    db "..aab......bcd.."
    db ".aeefc....bfghd."
    db ".aeffgc..bfghhd."
    db ".aefffgbbfgghij."
    db ".aeffffklgghhij."
    db ".cghffffgghhhij."
    db "..caeffklghhdj.."
    db "...aeefffghhd..."
    db "...bfffklghhd..."
    db "...cggffhhhij..."
    db "...dmhmhhmimj..."
    db "....dhhiiiij...."
    db ".....ddjjjj....."
    db "................"
    IA_END_ART ia_art_cloth_chest

ia_art_cloth_legs:
    db "................"
    db "................"
    db "...aaabbbbbcd..."
    db "..aeeefffffghd.."
    db "..biiiijjiiiid.."
    db "..cggggggghhkl.."
    db "..aeffbccbfghd.."
    db "..aefgc..bfghd.."
    db "..amfgc..bfgmd.."
    db "..aeegc..bffhd.."
    db "..amfgc..bfgmd.."
    db "..bfghd..cghhd.."
    db "..bfghd..cghkl.."
    db "..cghkl..dhkkl.."
    db "...cdl....dll..."
    db "................"
    IA_END_ART ia_art_cloth_legs

ia_art_cloth_boots:
    db "................"
    db "................"
    db "................"
    db "................"
    db "...aab....bbc..."
    db "..addeb..beefc.."
    db "..adgfc..beghi.."
    db "..adefc..befhi.."
    db "..adgfc..beghi.."
    db "..beefc..cffhj.."
    db ".beefhi..cffhkj."
    db "blllfhi..cfflllj"
    db "immmmmj..immmmmj"
    db ".iijjj....ijjjj."
    db "................"
    db "................"
    IA_END_ART ia_art_cloth_boots

ia_art_chain_helmet:
    db "................"
    db "................"
    db "................"
    db "....abaacbcd...."
    db "...aefeegfghd..."
    db "..aeee.ff.hghd.."
    db "..ae.gfeggg.ij.."
    db "..cgef.hf.hfhd.."
    db "..ae.hkkkkf.ij.."
    db "..bfgkkkkkkhhd.."
    db "..ae.kkkkkk.ij.."
    db "..cgikkkkkkiij.."
    db "..dhhdlllljiij.."
    db "...dd......jj..."
    db "................"
    db "................"
    IA_END_ART ia_art_chain_helmet

ia_art_chain_chest:
    db "................"
    db "................"
    db "..aaa......abc.."
    db ".adddc....adefc."
    db ".add.fb..gd.hfc."
    db ".adiiieggieefhj."
    db ".add.ediiii.hhj."
    db ".befid.ei.hffhj."
    db "..ba.eiiiee.cj.."
    db "...add.ed.hfc..."
    db "...g.eiieee.c..."
    db "...cfi.ee.hhj..."
    db "...cffhffhhhj..."
    db "....cffhhhhj...."
    db ".....ccjjjj....."
    db "................"
    IA_END_ART ia_art_chain_chest

ia_art_chain_legs:
    db "................"
    db "................"
    db "...aaabcabcbd..."
    db "..aeee.fe.fghd.."
    db "..ae.fgeege.ij.."
    db "..cffg.hg.ihij.."
    db "..ae.fcdbae.ij.."
    db "..aegfc..bgfhd.."
    db "..ae.hd..ae.ij.."
    db "..aeefc..bgghd.."
    db "..ae.hd..ae.ij.."
    db "..bgfhd..cfhhd.."
    db "..ae.ij..bg.ij.."
    db "..cfiij..dhiij.."
    db "...cjj....djj..."
    db "................"
    IA_END_ART ia_art_chain_legs

ia_art_chain_boots:
    db "................"
    db "................"
    db "................"
    db "................"
    db "...aab....bac..."
    db "..addeb..bedfc.."
    db "..ad.gh..ad.ij.."
    db "..adefc..befgh.."
    db "..ad.gh..ad.ij.."
    db "..aeefc..cffgh.."
    db ".add.ij..be.igj."
    db "ad.gggh..cfgf.ij"
    db "hgiiiij..hgiiiij"
    db ".hjjjj....hjjjj."
    db "................"
    db "................"
    IA_END_ART ia_art_chain_boots

ia_art_iron_helmet:
    db "................"
    db "................"
    db "................"
    db "....abbacccd...."
    db "...aeffeggghd..."
    db "..aefffeggghhd.."
    db "..bffffegghhhd.."
    db "..cgeggggggfhd.."
    db "..bfggiiiighhd.."
    db "..bfgiiiiiihhd.."
    db "..bfgiiiiiihhd.."
    db "..cghiiiiiihjk.."
    db "..dhhdllllkjjk.."
    db "...dd......kk..."
    db "................"
    db "................"
    IA_END_ART ia_art_iron_helmet

ia_art_iron_chest:
    db "................"
    db "................"
    db "..aab......bcd.."
    db ".aeefc....bfghd."
    db ".aeffgc..bfghhd."
    db ".aefffgbbfgghij."
    db ".aeffffffgghhij."
    db ".cghffffgghhhij."
    db "..caeffffghhdj.."
    db "...aeefffghhd..."
    db "...bffffgghhd..."
    db "...cggffhhhij..."
    db "...dhhhhhhiij..."
    db "....dhhiiiij...."
    db ".....ddjjjj....."
    db "................"
    IA_END_ART ia_art_iron_chest

ia_art_iron_legs:
    db "................"
    db "................"
    db "...aaabbbbbcd..."
    db "..aeeefffffghd.."
    db "..bffffeeffhhd.."
    db "..cggggggghhij.."
    db "..aeffbccbfghd.."
    db "..aefgc..bfghd.."
    db "..aefgc..bfghd.."
    db "..aeegc..bffhd.."
    db "..aefgc..bfghd.."
    db "..bfghd..cghhd.."
    db "..bfghd..cghij.."
    db "..cghij..dhiij.."
    db "...cdj....djj..."
    db "................"
    IA_END_ART ia_art_iron_legs

ia_art_iron_boots:
    db "................"
    db "................"
    db "................"
    db "................"
    db "...aab....bbc..."
    db "..addeb..beefc.."
    db "..adefc..befgh.."
    db "..adefc..befgh.."
    db "..adefc..befgh.."
    db "..beefc..cffgi.."
    db ".beefgh..cffgji."
    db "beeffgh..cffggji"
    db "hggjjji..hgjjjji"
    db ".hhiii....hiiii."
    db "................"
    db "................"
    IA_END_ART ia_art_iron_boots

ia_art_flint:
    db "................"
    db "................"
    db "........aa......"
    db "......abcca....."
    db ".....acdcefg...."
    db "....acdceeffg..."
    db "...acceeeffhi..."
    db "..aceeeefffhi..."
    db "..jeeefffffhi..."
    db "...jeefffffhhi.."
    db "....jeffffhhi..."
    db ".....jffhhii...."
    db "......ggii......"
    db "................"
    db "................"
    db "................"
    IA_END_ART ia_art_flint

ia_art_pork_raw:
    db "................"
    db "................"
    db ".....aaab......."
    db "...acdddeb......"
    db "..adffddeeb....."
    db "..adfddeeeegb..."
    db ".adddeeheeddeb.."
    db ".adddeeehhedeeb."
    db ".bedeeeeeeeeiij."
    db "..gdeeeeeeeeiij."
    db "..beiiiiiiiiiij."
    db "...bkeiiiiiiiij."
    db ".....bjjjjjjjj.."
    db "................"
    db "................"
    db "................"
    IA_END_ART ia_art_pork_raw

ia_art_pork_cooked:
    db "................"
    db "................"
    db ".....aaab......."
    db "...acdddeb......"
    db "..adffddeeb....."
    db "..adfddeeeegb..."
    db ".adddeeheedheb.."
    db ".adddeheeehdeeb."
    db ".bedeheeeheehij."
    db "..kdheeeheehiij."
    db "..beiiihiihiiij."
    db "...bleiiiiiiiij."
    db ".....bjjjjjjjj.."
    db "................"
    db "................"
    db "................"
    IA_END_ART ia_art_pork_cooked

ia_art_painting:
    db "................"
    db ".aaaaaaaaaaaaaa."
    db ".abbbbbbbbbbbba."
    db ".abccccccccccda."
    db ".abceeeeeeeefda."
    db ".abceeeeeeggfda."
    db ".abceehheeggfda."
    db ".abciiiiiiiifda."
    db ".abcijjiiijjfda."
    db ".abcjjjjjjjjfda."
    db ".abckkkkkkkkfda."
    db ".abcklkkkklkfda."
    db ".acfllllllllfda."
    db ".afddddddddddma."
    db ".aaaaaaaaaaaaaa."
    db "................"
    IA_END_ART ia_art_painting

ia_art_sign:
    db "................"
    db "..aaaaaaaaaaaa.."
    db ".abbbbbbbbbbbba."
    db ".abccccccccccda."
    db ".acceccccccccda."
    db ".accccccccecfda."
    db ".accccceccccfda."
    db ".acfffffffffdda."
    db ".afddddddddddga."
    db "..aaaaahhaaaaa.."
    db "......ahia......"
    db "......ahia......"
    db "......ahia......"
    db "......ahia......"
    db "......ahia......"
    db "......aaaa......"
    IA_END_ART ia_art_sign

ia_art_door:
    db "...abbcdefgeb..."
    db "...ahhijklmnb..."
    db "...ah..ok..pb..."
    db "...bq..rs..tc..."
    db "...bquprsvwtc..."
    db "...bq..rs..tc..."
    db "...xy..zA..te..."
    db "...xBoCzDEFte..."
    db "...xGoCzGEFHe..."
    db "...arIBJKLMNf..."
    db "...aOmysPQRNf..."
    db "...aSIBJKLTUf..."
    db "...VWvXzYZX0g..."
    db "...VW12B3450g..."
    db "...V6m7y0q70g..."
    db "...ga89df#$be..."
    IA_END_ART ia_art_door

ia_art_bucket:
    db "................"
    db "....aaaaaaaa...."
    db "..aabcccccccaa.."
    db ".abcddeeeeefcga."
    db ".abdeeeedeeefga."
    db "..acceeeeefcga.."
    db "..abccccccccga.."
    db "..ahiihjjjkkka.."
    db "..aibbihhhjjka.."
    db "..aibbihhhjjka.."
    db "...aibihhjjka..."
    db "...aibihhjjka..."
    db "...aibihhjjka..."
    db "....aibhhjka...."
    db ".....aaaaaa....."
    db "................"
    IA_END_ART ia_art_bucket

; ---------------------------------------------------------------- palettes
align 4
ia_pal_iron_shovel:  ; iron_shovel
    IA_PAL 'a',0x33363d, 'b',0xf7f8fa, 'c',0xdde0e4, 'd',0xbfc3c9
    IA_PAL 'e',0x979ba4, 'f',0x6e727b, 'g',0x4a3419, 'h',0x6f5028
    IA_PAL 'i',0x2a1d0e, 'j',0x9c7a42
    dd 0
ia_pal_iron_pick:  ; iron_pickaxe
    IA_PAL 'a',0x33363d, 'b',0xf7f8fa, 'c',0xdde0e4, 'd',0x979ba4
    IA_PAL 'e',0x4a3419, 'f',0x2a1d0e, 'g',0x6f5028, 'h',0xbfc3c9
    IA_PAL 'i',0x9c7a42
    dd 0
ia_pal_iron_axe:  ; iron_axe
    IA_PAL 'a',0x33363d, 'b',0xf7f8fa, 'c',0xdde0e4, 'd',0x979ba4
    IA_PAL 'e',0x4a3419, 'f',0x2a1d0e, 'g',0xbfc3c9, 'h',0x6e727b
    IA_PAL 'i',0x9c7a42, 'j',0x6f5028
    dd 0
ia_pal_flint_steel:  ; flint_and_steel
    IA_PAL 'a',0x2b2d33, 'b',0xcdd0d6, 'c',0x6f747e, 'd',0xf1f2f5
    IA_PAL 'e',0x121216, 'f',0x3a3a42, 'g',0x26262c
    dd 0
ia_pal_apple:  ; apple
    IA_PAL 'a',0x2f431b, 'b',0x1f360f, 'c',0x2f1d10, 'd',0x273c15
    IA_PAL 'e',0x8bd656, 'f',0x56ad2e, 'g',0x8a5a30, 'h',0x2f7a1f
    IA_PAL 'i',0x13270a, 'j',0x4e1818, 'k',0x450f11, 'l',0x26160c
    IA_PAL 'm',0x6b4423, 'n',0x312110, 'o',0x322310, 'p',0xee4a4a
    IA_PAL 'q',0xd02c36, 'r',0x35130e, 's',0x491414, 't',0xa21a2e
    IA_PAL 'u',0x421113, 'v',0x401814, 'w',0xffd2ca, 'x',0x3e0c10
    IA_PAL 'y',0x36090f
    dd 0
ia_pal_bow:  ; bow
    IA_PAL 'a',0x6f5028, 'b',0x2a1d0e, 'c',0x9c7a42, 'd',0x77777c
    IA_PAL 'e',0x55565a, 'f',0xa9a9ad
    dd 0
ia_pal_arrow:  ; arrow
    IA_PAL 'a',0x8e8e98, 'b',0xf7f7fa, 'c',0xdcdce2, 'd',0x38383f
    IA_PAL 'e',0xabaab4, 'f',0x8a6a3c, 'g',0xb8945f, 'h',0x3f3328
    IA_PAL 'i',0xf4f4ec, 'j',0xcfcfc4
    dd 0
ia_pal_coal:  ; coal
    IA_PAL 'a',0x1f1f22, 'b',0x121215, 'c',0x9a9aa6, 'd',0x5a5a64
    IA_PAL 'e',0x0a0a0c, 'f',0x34343b, 'g',0x4c4c56, 'h',0x232329
    IA_PAL 'i',0x070708
    dd 0
ia_pal_diamond:  ; diamond
    IA_PAL 'a',0x487068, 'b',0x657270, 'c',0x216a61, 'd',0x13594d
    IA_PAL 'e',0xa1fbe8, 'f',0xe2fffb, 'g',0x4aedd9, 'h',0x2bc7ac
    IA_PAL 'i',0x1aa78e, 'j',0x0b4b3f, 'k',0x0f7a6b, 'l',0x063630
    IA_PAL 'm',0x0b4d42, 'n',0x04221d
    dd 0
ia_pal_iron_ingot:  ; iron_ingot
    IA_PAL 'a',0x515153, 'b',0xffffff, 'c',0xe8e8ee, 'd',0x84848f
    IA_PAL 'e',0x2e2e33, 'f',0x4a4a4e, 'g',0xbcbcc6
    dd 0
ia_pal_gold_ingot:  ; gold_ingot
    IA_PAL 'a',0x584f37, 'b',0xfffbc4, 'c',0xfde74a, 'd',0xb06a0a
    IA_PAL 'e',0x422603, 'f',0x584914, 'g',0xe8b01a
    dd 0
ia_pal_iron_sword:  ; iron_sword
    IA_PAL 'a',0x33363d, 'b',0xf7f8fa, 'c',0xdde0e4, 'd',0xbfc3c9
    IA_PAL 'e',0x979ba4, 'f',0x2a1d0e, 'g',0x4a3419, 'h',0x9c7a42
    dd 0
ia_pal_wood_sword:  ; wooden_sword
    IA_PAL 'a',0x2e2010, 'b',0xb08840, 'c',0x967232, 'd',0x7e5f28
    IA_PAL 'e',0x664c1e, 'f',0x2a1d0e, 'g',0x4a3419, 'h',0x9c7a42
    dd 0
ia_pal_wood_shovel:  ; wooden_shovel
    IA_PAL 'a',0x2e2010, 'b',0xb08840, 'c',0x967232, 'd',0x7e5f28
    IA_PAL 'e',0x664c1e, 'f',0x4e3916, 'g',0x4a3419, 'h',0x6f5028
    IA_PAL 'i',0x2a1d0e, 'j',0x9c7a42
    dd 0
ia_pal_wood_pick:  ; wooden_pickaxe
    IA_PAL 'a',0x2e2010, 'b',0xb08840, 'c',0x967232, 'd',0x664c1e
    IA_PAL 'e',0x4a3419, 'f',0x2a1d0e, 'g',0x6f5028, 'h',0x7e5f28
    IA_PAL 'i',0x9c7a42
    dd 0
ia_pal_wood_axe:  ; wooden_axe
    IA_PAL 'a',0x2e2010, 'b',0xb08840, 'c',0x967232, 'd',0x664c1e
    IA_PAL 'e',0x4a3419, 'f',0x2a1d0e, 'g',0x7e5f28, 'h',0x4e3916
    IA_PAL 'i',0x9c7a42, 'j',0x6f5028
    dd 0
ia_pal_stone_sword:  ; stone_sword
    IA_PAL 'a',0x2c2c30, 'b',0xc2c2c2, 'c',0xa8a8a8, 'd',0x8e8e8e
    IA_PAL 'e',0x565656, 'f',0x727272, 'g',0x2a1d0e, 'h',0x4a3419
    IA_PAL 'i',0x9c7a42
    dd 0
ia_pal_stone_shovel:  ; stone_shovel
    IA_PAL 'a',0x2c2c30, 'b',0xc2c2c2, 'c',0xa8a8a8, 'd',0x8e8e8e
    IA_PAL 'e',0x565656, 'f',0x727272, 'g',0x4a3419, 'h',0x6f5028
    IA_PAL 'i',0x2a1d0e, 'j',0x9c7a42
    dd 0
ia_pal_stone_pick:  ; stone_pickaxe
    IA_PAL 'a',0x2c2c30, 'b',0xc2c2c2, 'c',0xa8a8a8, 'd',0x565656
    IA_PAL 'e',0x4a3419, 'f',0x2a1d0e, 'g',0x6f5028, 'h',0x8e8e8e
    IA_PAL 'i',0x727272, 'j',0x9c7a42
    dd 0
ia_pal_stone_axe:  ; stone_axe
    IA_PAL 'a',0x2c2c30, 'b',0xc2c2c2, 'c',0xa8a8a8, 'd',0x565656
    IA_PAL 'e',0x4a3419, 'f',0x2a1d0e, 'g',0x8e8e8e, 'h',0x727272
    IA_PAL 'i',0x9c7a42, 'j',0x6f5028
    dd 0
ia_pal_diamond_sword:  ; diamond_sword
    IA_PAL 'a',0x043a3f, 'b',0xe6fffd, 'c',0x8ff3ee, 'd',0x42ded4
    IA_PAL 'e',0x1ba7a2, 'f',0x2a1d0e, 'g',0x4a3419, 'h',0x9c7a42
    dd 0
ia_pal_diamond_shovel:  ; diamond_shovel
    IA_PAL 'a',0x043a3f, 'b',0xe6fffd, 'c',0x8ff3ee, 'd',0x42ded4
    IA_PAL 'e',0x1ba7a2, 'f',0x0c696c, 'g',0x4a3419, 'h',0x6f5028
    IA_PAL 'i',0x2a1d0e, 'j',0x9c7a42
    dd 0
ia_pal_diamond_pick:  ; diamond_pickaxe
    IA_PAL 'a',0x043a3f, 'b',0xe6fffd, 'c',0x8ff3ee, 'd',0x1ba7a2
    IA_PAL 'e',0x4a3419, 'f',0x2a1d0e, 'g',0x6f5028, 'h',0x42ded4
    IA_PAL 'i',0x9c7a42
    dd 0
ia_pal_diamond_axe:  ; diamond_axe
    IA_PAL 'a',0x043a3f, 'b',0xe6fffd, 'c',0x8ff3ee, 'd',0x1ba7a2
    IA_PAL 'e',0x4a3419, 'f',0x2a1d0e, 'g',0x42ded4, 'h',0x0c696c
    IA_PAL 'i',0x9c7a42, 'j',0x6f5028
    dd 0
ia_pal_stick:  ; stick
    IA_PAL 'a',0x4a3419, 'b',0x2a1d0e, 'c',0x9c7a42
    dd 0
ia_pal_bowl:  ; bowl
    IA_PAL 'a',0x4d3d29, 'b',0x463420, 'c',0x3a2b1b, 'd',0xe0ba7e
    IA_PAL 'e',0xc89c60, 'f',0x362616, 'g',0x6a4824, 'h',0x4a3016
    IA_PAL 'i',0xa87c46, 'j',0x3b2918, 'k',0x33200d, 'l',0x26180b
    IA_PAL 'm',0x664420, 'n',0xb88a50, 'o',0x1d1108, 'p',0x332313
    IA_PAL 'q',0x160c05
    dd 0
ia_pal_stew:  ; mushroom_stew
    IA_PAL 'a',0x4d3d29, 'b',0x463420, 'c',0x504333, 'd',0xe0ba7e
    IA_PAL 'e',0xc89c60, 'f',0x4c3e2e, 'g',0xf2dfba, 'h',0xc8402f
    IA_PAL 'i',0xea644e, 'j',0x7aa84a, 'k',0xdfc596, 'l',0xfff0e0
    IA_PAL 'm',0x8a5a34, 'n',0xa87c46, 'o',0x3b2918, 'p',0xc8a878
    IA_PAL 'q',0xaa7a4c, 'r',0x26180b, 's',0x664420, 't',0xb88a50
    IA_PAL 'u',0x33200d, 'v',0x4a3016, 'w',0x1d1108, 'x',0x332313
    IA_PAL 'y',0x160c05
    dd 0
ia_pal_gold_sword:  ; golden_sword
    IA_PAL 'a',0x5a3207, 'b',0xfff7a8, 'c',0xffe450, 'd',0xf6c524
    IA_PAL 'e',0xd98f16, 'f',0x2a1d0e, 'g',0x4a3419, 'h',0x9c7a42
    dd 0
ia_pal_gold_shovel:  ; golden_shovel
    IA_PAL 'a',0x5a3207, 'b',0xfff7a8, 'c',0xffe450, 'd',0xf6c524
    IA_PAL 'e',0xd98f16, 'f',0xa05c0a, 'g',0x4a3419, 'h',0x6f5028
    IA_PAL 'i',0x2a1d0e, 'j',0x9c7a42
    dd 0
ia_pal_gold_pick:  ; golden_pickaxe
    IA_PAL 'a',0x5a3207, 'b',0xfff7a8, 'c',0xffe450, 'd',0xd98f16
    IA_PAL 'e',0x4a3419, 'f',0x2a1d0e, 'g',0x6f5028, 'h',0xf6c524
    IA_PAL 'i',0x9c7a42
    dd 0
ia_pal_gold_axe:  ; golden_axe
    IA_PAL 'a',0x5a3207, 'b',0xfff7a8, 'c',0xffe450, 'd',0xd98f16
    IA_PAL 'e',0x4a3419, 'f',0x2a1d0e, 'g',0xf6c524, 'h',0xa05c0a
    IA_PAL 'i',0x9c7a42, 'j',0x6f5028
    dd 0
ia_pal_string:  ; string
    IA_PAL 'a',0xfafafa, 'b',0xdcdce4, 'c',0xa2a2ae
    dd 0
ia_pal_feather:  ; feather
    IA_PAL 'a',0x3c3c44, 'b',0x54545b, 'c',0x8a8a98, 'd',0x5d5d62
    IA_PAL 'e',0xcfcfd8, 'f',0xe8e8ee, 'g',0xb0b0bc, 'h',0x4a4a51
    IA_PAL 'i',0xffffff
    dd 0
ia_pal_sulphur:  ; gunpowder
    IA_PAL 'a',0x19191b, 'b',0x121215, 'c',0x6a6a74, 'd',0x4e4e58
    IA_PAL 'e',0xb8b8c2, 'f',0x25252c, 'g',0x33333c, 'h',0x0c0c0e
    dd 0
ia_pal_wood_hoe:  ; wooden_hoe
    IA_PAL 'a',0x2e2010, 'b',0xb08840, 'c',0x967232, 'd',0x664c1e
    IA_PAL 'e',0x7e5f28, 'f',0x4a3419, 'g',0x2a1d0e, 'h',0x6f5028
    IA_PAL 'i',0x4e3916, 'j',0x9c7a42
    dd 0
ia_pal_stone_hoe:  ; stone_hoe
    IA_PAL 'a',0x2c2c30, 'b',0xc2c2c2, 'c',0xa8a8a8, 'd',0x565656
    IA_PAL 'e',0x8e8e8e, 'f',0x4a3419, 'g',0x2a1d0e, 'h',0x6f5028
    IA_PAL 'i',0x727272, 'j',0x9c7a42
    dd 0
ia_pal_iron_hoe:  ; iron_hoe
    IA_PAL 'a',0x33363d, 'b',0xf7f8fa, 'c',0xdde0e4, 'd',0x979ba4
    IA_PAL 'e',0xbfc3c9, 'f',0x4a3419, 'g',0x2a1d0e, 'h',0x6f5028
    IA_PAL 'i',0x6e727b, 'j',0x9c7a42
    dd 0
ia_pal_diamond_hoe:  ; diamond_hoe
    IA_PAL 'a',0x043a3f, 'b',0xe6fffd, 'c',0x8ff3ee, 'd',0x1ba7a2
    IA_PAL 'e',0x42ded4, 'f',0x4a3419, 'g',0x2a1d0e, 'h',0x6f5028
    IA_PAL 'i',0x0c696c, 'j',0x9c7a42
    dd 0
ia_pal_gold_hoe:  ; golden_hoe
    IA_PAL 'a',0x5a3207, 'b',0xfff7a8, 'c',0xffe450, 'd',0xd98f16
    IA_PAL 'e',0xf6c524, 'f',0x4a3419, 'g',0x2a1d0e, 'h',0x6f5028
    IA_PAL 'i',0xa05c0a, 'j',0x9c7a42
    dd 0
ia_pal_seeds:  ; wheat_seeds
    IA_PAL 'a',0x424f29, 'b',0x344618, 'c',0x273a11, 'd',0xcfe884
    IA_PAL 'e',0x9dc84c, 'f',0x70a032, 'g',0x4a7020, 'h',0x1c2c0c
    dd 0
ia_pal_wheat:  ; wheat
    IA_PAL 'a',0x584d2f, 'b',0xffeaa0, 'c',0xc8902c, 'd',0x49330e
    IA_PAL 'e',0xe9c45a, 'f',0x52421b, 'g',0x8f5f18, 'h',0x392608
    IA_PAL 'i',0x4d3e1b, 'j',0xd8b45c, 'k',0x6e4e16, 'l',0x40310f
    IA_PAL 'm',0xa98630
    dd 0
ia_pal_bread:  ; bread
    IA_PAL 'a',0x4c351a, 'b',0x442c14, 'c',0xdca24e, 'd',0xc3823a
    IA_PAL 'e',0xfff0c4, 'f',0x9a5a2a, 'g',0x361f0e, 'h',0xc4813a
    dd 0
ia_pal_cloth_helmet:  ; leather_helmet
    IA_PAL 'a',0x2b1b11, 'b',0x271910, 'c',0x21150d, 'd',0x1a110b
    IA_PAL 'e',0x99613d, 'f',0x8a5737, 'g',0x764a2f, 'h',0x5f3c26
    IA_PAL 'i',0xa8794a, 'j',0x6a4426, 'k',0x2a1a10, 'l',0xc9a56a
    IA_PAL 'm',0x1e130c, 'n',0x442b1b, 'o',0x130c08, 'p',0x080503
    dd 0
ia_pal_cloth_chest:  ; leather_chestplate
    IA_PAL 'a',0x2b1b11, 'b',0x271910, 'c',0x21150d, 'd',0x1a110b
    IA_PAL 'e',0x99613d, 'f',0x8a5737, 'g',0x764a2f, 'h',0x5f3c26
    IA_PAL 'i',0x442b1b, 'j',0x130c08, 'k',0xa8794a, 'l',0x6a4426
    IA_PAL 'm',0xc9a56a
    dd 0
ia_pal_cloth_legs:  ; leather_leggings
    IA_PAL 'a',0x2b1b11, 'b',0x271910, 'c',0x21150d, 'd',0x1a110b
    IA_PAL 'e',0x99613d, 'f',0x8a5737, 'g',0x764a2f, 'h',0x5f3c26
    IA_PAL 'i',0x3f2a18, 'j',0xcfcfd6, 'k',0x442b1b, 'l',0x130c08
    IA_PAL 'm',0xc9a56a
    dd 0
ia_pal_cloth_boots:  ; leather_boots
    IA_PAL 'a',0x2b1b11, 'b',0x271910, 'c',0x21150d, 'd',0x99613d
    IA_PAL 'e',0x8a5737, 'f',0x764a2f, 'g',0xc9a56a, 'h',0x5f3c26
    IA_PAL 'i',0x1a110b, 'j',0x130c08, 'k',0x442b1b, 'l',0x6a4426
    IA_PAL 'm',0x3f2a18
    dd 0
ia_pal_chain_helmet:  ; chainmail_helmet
    IA_PAL 'a',0x2e2e2e, 'b',0x282828, 'c',0x222222, 'd',0x1b1b1b
    IA_PAL 'e',0xf4f4f4, 'f',0xd0d0d0, 'g',0xa9a9a9, 'h',0x7c7c7c
    IA_PAL 'i',0x4e4e4e, 'j',0x141414, 'k',0x1c1c1c, 'l',0x0c0c0c
    dd 0
ia_pal_chain_chest:  ; chainmail_chestplate
    IA_PAL 'a',0x2e2e2e, 'b',0x222222, 'c',0x1b1b1b, 'd',0xf4f4f4
    IA_PAL 'e',0xa9a9a9, 'f',0x7c7c7c, 'g',0x282828, 'h',0x4e4e4e
    IA_PAL 'i',0xd0d0d0, 'j',0x141414
    dd 0
ia_pal_chain_legs:  ; chainmail_leggings
    IA_PAL 'a',0x2e2e2e, 'b',0x282828, 'c',0x222222, 'd',0x1b1b1b
    IA_PAL 'e',0xf4f4f4, 'f',0xa9a9a9, 'g',0xd0d0d0, 'h',0x7c7c7c
    IA_PAL 'i',0x4e4e4e, 'j',0x141414
    dd 0
ia_pal_chain_boots:  ; chainmail_boots
    IA_PAL 'a',0x2e2e2e, 'b',0x282828, 'c',0x222222, 'd',0xf4f4f4
    IA_PAL 'e',0xd0d0d0, 'f',0xa9a9a9, 'g',0x7c7c7c, 'h',0x1b1b1b
    IA_PAL 'i',0x4e4e4e, 'j',0x141414
    dd 0
ia_pal_iron_helmet:  ; iron_helmet
    IA_PAL 'a',0x2b2b2e, 'b',0x272729, 'c',0x222224, 'd',0x1c1c1e
    IA_PAL 'e',0xfafafa, 'f',0xd8d8d8, 'g',0xb6b6b6, 'h',0x8c8c8c
    IA_PAL 'i',0x1c1c20, 'j',0x5e5e5e, 'k',0x151517, 'l',0x0c0c0e
    dd 0
ia_pal_iron_chest:  ; iron_chestplate
    IA_PAL 'a',0x2b2b2e, 'b',0x272729, 'c',0x222224, 'd',0x1c1c1e
    IA_PAL 'e',0xfafafa, 'f',0xd8d8d8, 'g',0xb6b6b6, 'h',0x8c8c8c
    IA_PAL 'i',0x5e5e5e, 'j',0x151517
    dd 0
ia_pal_iron_legs:  ; iron_leggings
    IA_PAL 'a',0x2b2b2e, 'b',0x272729, 'c',0x222224, 'd',0x1c1c1e
    IA_PAL 'e',0xfafafa, 'f',0xd8d8d8, 'g',0xb6b6b6, 'h',0x8c8c8c
    IA_PAL 'i',0x5e5e5e, 'j',0x151517
    dd 0
ia_pal_iron_boots:  ; iron_boots
    IA_PAL 'a',0x2b2b2e, 'b',0x272729, 'c',0x222224, 'd',0xfafafa
    IA_PAL 'e',0xd8d8d8, 'f',0xb6b6b6, 'g',0x8c8c8c, 'h',0x1c1c1e
    IA_PAL 'i',0x151517, 'j',0x5e5e5e
    dd 0
ia_pal_diamond_helmet:  ; diamond_helmet
    IA_PAL 'a',0x28393c, 'b',0x183738, 'c',0x0e3636, 'd',0x092f2e
    IA_PAL 'e',0xd2fff9, 'f',0x78f3e3, 'g',0x44ebd6, 'h',0x27c3aa
    IA_PAL 'i',0x06282a, 'j',0x0f7567, 'k',0x042122, 'l',0x031217
    dd 0
ia_pal_diamond_chest:  ; diamond_chestplate
    IA_PAL 'a',0x28393c, 'b',0x183738, 'c',0x0e3636, 'd',0x092f2e
    IA_PAL 'e',0xd2fff9, 'f',0x78f3e3, 'g',0x44ebd6, 'h',0x27c3aa
    IA_PAL 'i',0x0f7567, 'j',0x042122
    dd 0
ia_pal_diamond_legs:  ; diamond_leggings
    IA_PAL 'a',0x28393c, 'b',0x183738, 'c',0x0e3636, 'd',0x092f2e
    IA_PAL 'e',0xd2fff9, 'f',0x78f3e3, 'g',0x44ebd6, 'h',0x27c3aa
    IA_PAL 'i',0x0f7567, 'j',0x042122
    dd 0
ia_pal_diamond_boots:  ; diamond_boots
    IA_PAL 'a',0x28393c, 'b',0x183738, 'c',0x0e3636, 'd',0xd2fff9
    IA_PAL 'e',0x78f3e3, 'f',0x44ebd6, 'g',0x27c3aa, 'h',0x092f2e
    IA_PAL 'i',0x042122, 'j',0x0f7567
    dd 0
ia_pal_gold_helmet:  ; golden_helmet
    IA_PAL 'a',0x433618, 'b',0x43310a, 'c',0x422c07, 'd',0x3f2406
    IA_PAL 'e',0xfff27a, 'f',0xffdb2e, 'g',0xf7bd1c, 'h',0xe8941a
    IA_PAL 'i',0x4a2606, 'j',0xc2680f, 'k',0x381d04, 'l',0x221103
    dd 0
ia_pal_gold_chest:  ; golden_chestplate
    IA_PAL 'a',0x433618, 'b',0x43310a, 'c',0x422c07, 'd',0x3f2406
    IA_PAL 'e',0xfff27a, 'f',0xffdb2e, 'g',0xf7bd1c, 'h',0xe8941a
    IA_PAL 'i',0xc2680f, 'j',0x381d04
    dd 0
ia_pal_gold_legs:  ; golden_leggings
    IA_PAL 'a',0x433618, 'b',0x43310a, 'c',0x422c07, 'd',0x3f2406
    IA_PAL 'e',0xfff27a, 'f',0xffdb2e, 'g',0xf7bd1c, 'h',0xe8941a
    IA_PAL 'i',0xc2680f, 'j',0x381d04
    dd 0
ia_pal_gold_boots:  ; golden_boots
    IA_PAL 'a',0x433618, 'b',0x43310a, 'c',0x422c07, 'd',0xfff27a
    IA_PAL 'e',0xffdb2e, 'f',0xf7bd1c, 'g',0xe8941a, 'h',0x3f2406
    IA_PAL 'i',0x381d04, 'j',0xc2680f
    dd 0
ia_pal_flint:  ; flint
    IA_PAL 'a',0x222423, 'b',0x2b2c2c, 'c',0xa8acaa, 'd',0xd2d6d4
    IA_PAL 'e',0x7a7e80, 'f',0x4c5054, 'g',0x0f1011, 'h',0x2e3135
    IA_PAL 'i',0x090a0a, 'j',0x191a1a
    dd 0
ia_pal_pork_raw:  ; porkchop
    IA_PAL 'a',0x5a4643, 'b',0x563736, 'c',0x5a4c49, 'd',0xfbcbc4
    IA_PAL 'e',0xf29e9e, 'f',0xfff0ea, 'g',0x583e3c, 'h',0xfdd6d0
    IA_PAL 'i',0xd9707c, 'j',0x4e282b, 'k',0x522f30
    dd 0
ia_pal_pork_cooked:  ; cooked_porkchop
    IA_PAL 'a',0x513c2a, 'b',0x442f1c, 'c',0x544431, 'd',0xe0b07a
    IA_PAL 'e',0xbc8650, 'f',0xf6d8a4, 'g',0x342112, 'h',0x5c3418
    IA_PAL 'i',0x8e5c30, 'j',0x352011, 'k',0x4a3623, 'l',0x3d2816
    dd 0
ia_pal_painting:  ; painting
    IA_PAL 'a',0x2a170a, 'b',0xd9a468, 'c',0xb97f45, 'd',0x6a421f
    IA_PAL 'e',0x4f9be0, 'f',0x8f5c2f, 'g',0xffe066, 'h',0xffffff
    IA_PAL 'i',0x9fd8ff, 'j',0x5d6f8e, 'k',0x6cbf45, 'l',0x3f8a2c
    IA_PAL 'm',0x523316
    dd 0
ia_pal_gold_apple:  ; golden_apple
    IA_PAL 'a',0x2f431b, 'b',0x1f360f, 'c',0x2f1d10, 'd',0x273c15
    IA_PAL 'e',0x8bd656, 'f',0x56ad2e, 'g',0x8a5a30, 'h',0x2f7a1f
    IA_PAL 'i',0x13270a, 'j',0x52471c, 'k',0x503d08, 'l',0x26160c
    IA_PAL 'm',0x6b4423, 'n',0x323112, 'o',0x373a0c, 'p',0xffe45a
    IA_PAL 'q',0xf5c518, 'r',0x3a2a0a, 's',0x524212, 't',0xd99a0e
    IA_PAL 'u',0x4d3c10, 'v',0x443717, 'w',0xfffbe8, 'x',0x4b3707
    IA_PAL 'y',0x473005
    dd 0
ia_pal_sign:  ; oak_sign
    IA_PAL 'a',0x3a2711, 'b',0xe0bb85, 'c',0xc39a60, 'd',0x8a6636
    IA_PAL 'e',0xa98050, 'f',0xa67e48, 'g',0x6b4c26, 'h',0xb88f58
    IA_PAL 'i',0x7a5a30
    dd 0
ia_pal_door:  ; oak_door
    IA_PAL 'a',0x665332, 'b',0x614e2f, 'c',0x614f2f, 'd',0x665231
    IA_PAL 'e',0x645130, 'f',0x655131, 'g',0x635030, 'h',0x7a623b
    IA_PAL 'i',0x7b633c, 'j',0xa58550, 'k',0x7e653d, 'l',0x7f673e
    IA_PAL 'm',0x7d653d, 'n',0xa1824e, 'o',0xbc985b, 'p',0xb8955a
    IA_PAL 'q',0x7c643c, 'r',0xbf9b5d, 's',0x81683f, 't',0xb9965a
    IA_PAL 'u',0xb39157, 'v',0xb79459, 'w',0xb9955a, 'x',0x604d2f
    IA_PAL 'y',0x82693f, 'z',0xbe995c, 'A',0x83693f, 'B',0xa78751
    IA_PAL 'C',0xbc985c, 'D',0xa88751, 'E',0xba965a, 'F',0xb29057
    IA_PAL 'G',0xbf9a5d, 'H',0x7f663e, 'I',0xa0814e, 'J',0xa58650
    IA_PAL 'K',0x9e804d, 'L',0xa2834f, 'M',0x4a4a4a, 'N',0x836a40
    IA_PAL 'O',0x836a3f, 'P',0x7b643c, 'Q',0x7e663d, 'R',0x2c2c2c
    IA_PAL 'S',0xa88752, 'T',0xa3844f, 'U',0xa88852, 'V',0x604e2f
    IA_PAL 'W',0xb69359, 'X',0xbb975b, 'Y',0xbd995c, 'Z',0xb69358
    IA_PAL '0',0x81693f, '1',0xa0824e, '2',0xa48550, '3',0xa68651
    IA_PAL '4',0x9f814d, '5',0xa48450, '6',0x7c653c, '7',0x80673e
    IA_PAL '8',0x655231, '9',0x645131, '#',0x675332, '$',0x624f2f
    dd 0
ia_pal_bucket:  ; bucket
    IA_PAL 'a',0x2b3036, 'b',0xf4f6f8, 'c',0xdde2e8, 'd',0x565b63
    IA_PAL 'e',0x3e4248, 'f',0x262a2f, 'g',0x8f98a2, 'h',0xaab1b9
    IA_PAL 'i',0xd3d8de, 'j',0x848c95, 'k',0x5c646d
    dd 0
ia_pal_water_bucket:  ; water_bucket
    IA_PAL 'a',0x2b3036, 'b',0xf4f6f8, 'c',0xdde2e8, 'd',0x8fb4fa
    IA_PAL 'e',0x3f76e4, 'f',0x2548a8, 'g',0x8f98a2, 'h',0xaab1b9
    IA_PAL 'i',0xd3d8de, 'j',0x848c95, 'k',0x5c646d
    dd 0
ia_pal_lava_bucket:  ; lava_bucket
    IA_PAL 'a',0x2b3036, 'b',0xf4f6f8, 'c',0xdde2e8, 'd',0xffd04a
    IA_PAL 'e',0xe8701e, 'f',0xb83a0a, 'g',0x8f98a2, 'h',0xaab1b9
    IA_PAL 'i',0xd3d8de, 'j',0x848c95, 'k',0x5c646d
    dd 0

; ---------------------------------------------------------------- items
align 8
ia_icons:
    IA_ICON 256, ia_art_iron_shovel, ia_pal_iron_shovel
    IA_ICON 257, ia_art_iron_pick, ia_pal_iron_pick
    IA_ICON 258, ia_art_iron_axe, ia_pal_iron_axe
    IA_ICON 259, ia_art_flint_steel, ia_pal_flint_steel
    IA_ICON 260, ia_art_apple, ia_pal_apple
    IA_ICON 261, ia_art_bow, ia_pal_bow
    IA_ICON 262, ia_art_arrow, ia_pal_arrow
    IA_ICON 263, ia_art_coal, ia_pal_coal
    IA_ICON 264, ia_art_diamond, ia_pal_diamond
    IA_ICON 265, ia_art_iron_ingot, ia_pal_iron_ingot
    IA_ICON 266, ia_art_iron_ingot, ia_pal_gold_ingot
    IA_ICON 267, ia_art_iron_sword, ia_pal_iron_sword
    IA_ICON 268, ia_art_iron_sword, ia_pal_wood_sword
    IA_ICON 269, ia_art_iron_shovel, ia_pal_wood_shovel
    IA_ICON 270, ia_art_iron_pick, ia_pal_wood_pick
    IA_ICON 271, ia_art_iron_axe, ia_pal_wood_axe
    IA_ICON 272, ia_art_stone_sword, ia_pal_stone_sword
    IA_ICON 273, ia_art_stone_shovel, ia_pal_stone_shovel
    IA_ICON 274, ia_art_stone_pick, ia_pal_stone_pick
    IA_ICON 275, ia_art_stone_axe, ia_pal_stone_axe
    IA_ICON 276, ia_art_iron_sword, ia_pal_diamond_sword
    IA_ICON 277, ia_art_iron_shovel, ia_pal_diamond_shovel
    IA_ICON 278, ia_art_iron_pick, ia_pal_diamond_pick
    IA_ICON 279, ia_art_iron_axe, ia_pal_diamond_axe
    IA_ICON 280, ia_art_stick, ia_pal_stick
    IA_ICON 281, ia_art_bowl, ia_pal_bowl
    IA_ICON 282, ia_art_stew, ia_pal_stew
    IA_ICON 283, ia_art_iron_sword, ia_pal_gold_sword
    IA_ICON 284, ia_art_iron_shovel, ia_pal_gold_shovel
    IA_ICON 285, ia_art_iron_pick, ia_pal_gold_pick
    IA_ICON 286, ia_art_iron_axe, ia_pal_gold_axe
    IA_ICON 287, ia_art_string, ia_pal_string
    IA_ICON 288, ia_art_feather, ia_pal_feather
    IA_ICON 289, ia_art_sulphur, ia_pal_sulphur
    IA_ICON 290, ia_art_wood_hoe, ia_pal_wood_hoe
    IA_ICON 291, ia_art_stone_hoe, ia_pal_stone_hoe
    IA_ICON 292, ia_art_wood_hoe, ia_pal_iron_hoe
    IA_ICON 293, ia_art_wood_hoe, ia_pal_diamond_hoe
    IA_ICON 294, ia_art_wood_hoe, ia_pal_gold_hoe
    IA_ICON 295, ia_art_seeds, ia_pal_seeds
    IA_ICON 296, ia_art_wheat, ia_pal_wheat
    IA_ICON 297, ia_art_bread, ia_pal_bread
    IA_ICON 298, ia_art_cloth_helmet, ia_pal_cloth_helmet
    IA_ICON 299, ia_art_cloth_chest, ia_pal_cloth_chest
    IA_ICON 300, ia_art_cloth_legs, ia_pal_cloth_legs
    IA_ICON 301, ia_art_cloth_boots, ia_pal_cloth_boots
    IA_ICON 302, ia_art_chain_helmet, ia_pal_chain_helmet
    IA_ICON 303, ia_art_chain_chest, ia_pal_chain_chest
    IA_ICON 304, ia_art_chain_legs, ia_pal_chain_legs
    IA_ICON 305, ia_art_chain_boots, ia_pal_chain_boots
    IA_ICON 306, ia_art_iron_helmet, ia_pal_iron_helmet
    IA_ICON 307, ia_art_iron_chest, ia_pal_iron_chest
    IA_ICON 308, ia_art_iron_legs, ia_pal_iron_legs
    IA_ICON 309, ia_art_iron_boots, ia_pal_iron_boots
    IA_ICON 310, ia_art_iron_helmet, ia_pal_diamond_helmet
    IA_ICON 311, ia_art_iron_chest, ia_pal_diamond_chest
    IA_ICON 312, ia_art_iron_legs, ia_pal_diamond_legs
    IA_ICON 313, ia_art_iron_boots, ia_pal_diamond_boots
    IA_ICON 314, ia_art_iron_helmet, ia_pal_gold_helmet
    IA_ICON 315, ia_art_iron_chest, ia_pal_gold_chest
    IA_ICON 316, ia_art_iron_legs, ia_pal_gold_legs
    IA_ICON 317, ia_art_iron_boots, ia_pal_gold_boots
    IA_ICON 318, ia_art_flint, ia_pal_flint
    IA_ICON 319, ia_art_pork_raw, ia_pal_pork_raw
    IA_ICON 320, ia_art_pork_cooked, ia_pal_pork_cooked
    IA_ICON 321, ia_art_painting, ia_pal_painting
    IA_ICON 322, ia_art_apple, ia_pal_gold_apple
    IA_ICON 323, ia_art_sign, ia_pal_sign
    IA_ICON 324, ia_art_door, ia_pal_door
    IA_ICON 325, ia_art_bucket, ia_pal_bucket
    IA_ICON 326, ia_art_bucket, ia_pal_water_bucket
    IA_ICON 327, ia_art_bucket, ia_pal_lava_bucket

section .bss
alignb 16
item_tiles: resd 256 * 256

section .text

items_art_init:
    PROC_BEGIN
    xor ebx, ebx                     ; item index
.item:
    mov eax, ebx
    shl eax, 4
    lea rcx, [ia_icons]
    mov rsi, [rcx + rax]             ; picture
    mov r12, [rcx + rax + 8]         ; palette
    mov r13d, ebx
    shl r13d, 8                      ; first texel of the tile
    xor edi, edi                     ; texel
.texel:
    movzx edx, byte [rsi + rdi]
    xor eax, eax                     ; transparent
    cmp edx, '.'
    je .store
    mov rcx, r12
.entry:
    mov eax, [rcx]
    test eax, eax                    ; end of the palette
    jz .missing
    add rcx, 4
    mov r8d, eax
    shr r8d, 24
    cmp r8d, edx
    jne .entry
    and eax, 0x00FFFFFF
    jmp .store
.missing:
    mov eax, IA_MISSING
.store:
    lea ecx, [r13 + rdi]
    lea r8, [item_tiles]
    mov [r8 + rcx * 4], eax
    inc edi
    cmp edi, 256
    jb .texel
    inc ebx
    cmp ebx, NUM_ITEMS
    jb .item
    PROC_END
INIT items_art_init
