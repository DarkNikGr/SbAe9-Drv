# 05b — ZxR split map for commit 3

Status: read-only analysis, 2026-12-06. No driver source changed.
Basis: branch `sb-refactor` at `7fc3f98` (`board: add family and driver_id to
creative_board`). Commits 1 and the board part of commit 2 have already
landed (`bd42688`, `7fc3f98`); the root still uses `creative_is_zxr()`.
Line numbers are from that tree and will move as the split progresses.

## 0. Method and scope

- Function line ranges come from Universal Ctags:
  `ctags --output-format=json --fields=+ne -o - cards/z/zxr/<file>.c`.
- Macro, struct and table ranges come from the same run; contiguous macro
  blocks are grouped and every macro name is listed.
- “Depends” lists same-file helpers found by token scan of each function
  body, plus the cross-file static helpers/globals that the move would
  break. `chip->zxr.*` means the current embedded state; commit 3 replaces
  it with `chip->z` (family) plus the card state.
- Files: `zxr_core.c` (2226 lines + 2 board fields), `zxr_pcm.c` 1208,
  `zxr_seq.c` 1682, `zxr_outfx.c` 1080, `zxr_infx.c` 440, `zxr_dsp.c` 94,
  `zxr.h` 181 (`wc -l`).
- 227 function definitions are listed by ctags, plus 3
  `DEFINE_SHOW_ATTRIBUTE`, 1 `MODULE_INFO`, 30 file-scope variables,
  8 structs, 6 enums and 126 macros (25 contiguous blocks). Struct members
  and enumerators are covered by the struct/enum rows and the state split.

### Legend

| Tag | Meaning |
| --- | --- |
| `CORE` | target `cards/z/z_core.c` |
| `PCM` | target `cards/z/z_pcm.c` |
| `SEQ` | target `cards/z/z_seq.c` |
| `FX` | target `cards/z/z_fx.c` |
| `H` | target `cards/z/z.h` |
| `ZXR` | stays in `cards/z/zxr/` (`zxr.c`, `zxr_pcm.c`, `zxr.h`) |
| `GEN` | needs a generic export in `cards/common/` first |
| `P` | pure move: body unchanged except symbol/state rename |
| `H` | move with a card hook or descriptor field |
| `C` | card-only: body hard-codes ZxR pins/GPIO/codec/relay |
| `G` | move after a generic helper is exported |

## 1. `zxr.h` — types and state

| Lines | Symbol | Target | Type | Depends / blocker |
| --- | --- | --- | --- | --- |
| 6 | `__CREATIVE_ZXR_H` guard | `H` | P | replaced by `__CREATIVE_Z_H` |
| 12-13 | `ZXR_CAPTURE_TAG`, `ZXR_WUH_ADC` | `H` | H | mic/WUH capture tag and ADC become `z_card_desc` fields |
| 16-17 | `CREATIVE_XCAP_WUH`, `CREATIVE_WUH_STREAM_IDX` | `GEN` (`cards/common/creative.h`) | P | `cards/common/pcm.c:3050,3088` and the IRQ handler use them; not Z-only |
| 23-28 | `ZXR_DBPRO_CAD`, `ZXR_XCAP_OPTICAL_IN`, `ZXR_XCAP_LINE_IN`, `ZXR_OPTICAL_IN_PCM`, `ZXR_LINE_IN_PCM`, `CREATIVE_XCAP_SLOTS` | `ZXR` | C | DBpro slot numbers; `CREATIVE_XCAP_SLOTS` must stay the maximum (5) in `creative.h` |
| 32-36 | `enum zxr_output` | `H` | P | `zxr_core.c` output state machine |
| 39-46 | `enum zxr_speaker_cfg` | `H` | P | `zxr_outfx.c` speaker config |
| 48-52 | `enum zxr_dsp_playback_ref` | `H` | P | `zxr_seq.c` DSP stream ref |
| 54-60 | `enum zxr_pcm_path` | `H` | P | `zxr_pcm.c` path switch |
| 62-67 | `struct zxr_retained_dma` | `H` | P | `zxr_pcm.c` retained[] |
| 69-95 | `enum zxr_infx_control` | `H` | P | `zxr_infx.c`, `zxr_state.infx_*` |
| 97-99 | `struct zxr_infx_state` | `H` | P | same |
| 102-177 | `struct zxr_state` | split `H` + `ZXR` | H | see below |

### State split

`struct z_state` (family, `z.h`) keeps: `mutex`, `start_lock`,
`retained[Z_PCM_COUNT]`, `in_reset`, `codec_valid`, `streams_touched`,
`irq_registered`, `output`, `output_valid`, `processed_route_ready`,
`src_clock`, `playback_nid`, `dsp_playback_ref`, `dsp_ref_floor`,
`dsp_ref_bindings`, `volume[2]`, `muted`, `speaker_cfg`, `reneg_runtime`,
`jack_present`, `jack_valid`, `jack_sampled`, `capture_volume[2]`,
`mic_boost`, `capture_enabled`, `mic_needs_setup`,
`infx_requested/applied`, `infx_valid`, `capture_primed`,
`capture_diag_done`, `wuh_pcm`, `wuh_format`, `wuh_pin_touched`,
`outfx`, `monitor`, `monitor_level`, `monitor_active`, `monitor_ctl`,
`capture_dirty`, `boost_dirty`.

`struct zxr_state` (card, `zxr.h`) keeps: `dbpro_wakes`, `dbpro_gone`,
`dbpro_hotplug`, `optical_ready`, `optical_touched`,
`optical_retry_blocked`, `optical_nonaudio`, `hp_high_gain`,
`hp_gain_valid`, `hp_load_requested`, `hp_gain_ctl`, `direct_cleanup`,
`direct_hp`, `line_in_enabled`, `line_in_prepared`.

## 2. `zxr_core.c`

`MODULE_INFO(zxr_revision, "22")` at 11 is card-only (ZXR; P).
`DEFINE_SHOW_ATTRIBUTE` at 698, 977, 1034 define the debugfs fops for the
functions below.

| Lines | Symbol | Target | Type | Depends / blocker |
| --- | --- | --- | --- | --- |
| 11 | `MODULE_INFO(zxr_revision, "22")` | ZXR | C | ZxR build revision; not family |
| 76-79 | `zxr_direct_pin` | ZXR | C | `chip->zxr.direct_hp`, `ZXR_ACM_HP_PIN`, `ZXR_FRONT_PIN` |
| 81-90 | `zxr_read` | CORE | P | `creative_corb_send_verb_sync`, `creative_verb` |
| 92-97 | `zxr_write` | CORE | P | `zxr_read` |
| 99-102 | `zxr_chip_verb` | CORE | P | `zxr_write` |
| 104-118 | `zxr_codec_id` | CORE | P | `zxr_read`, `AC_PAR_VENDOR_ID`, `AC_PAR_SUBSYSTEM_ID`; expected SSID passed by caller |
| 126-144 | `zxr_dbpro_present` | ZXR | C | `chip->codec_mask`, `STATESTS`, `chip->zxr.dbpro_hotplug` |
| 154-207 | `creative_zxr_dbpro_ready` | ZXR | C | `zxr_codec_id`, `zxr_dbpro_present`, `creative_zxr_wake_dbpro_node` |
| 209-245 | `zxr_identify` | ZXR | C | `zxr_codec_id`, `creative_codec_name`, `codec_ok_mask`, DBpro |
| 247-263 | `zxr_set_dac_volume` | CORE | H | `zxr_write`, `chip->zxr.muted/volume`; DAC NID from `dacs[]` |
| 265-282 | `zxr_set_volume` | CORE | H | `zxr_set_dac_volume`, `ZXR_DAC/ACM_PIN_DAC/REAR_DAC`; use `dacs[]` |
| 286-294 | `zxr_volume_info` | CORE | P | `ZXR_VOLUME_MAX` |
| 296-306 | `zxr_volume_get` | CORE | P | `chip->zxr.mutex/volume` |
| 308-315 | `zxr_mixer_ready` | CORE | P | `creative_dead`, `unloading`, `suspended`, `dsp_done` |
| 317-349 | `zxr_volume_put` | CORE | P | `zxr_mixer_ready`, `zxr_set_volume` |
| 351-359 | `zxr_master_volume` | CORE | P | callbacks above |
| 368-378 | `zxr_master_switch_get` | CORE | P | `chip->zxr.muted` |
| 380-409 | `zxr_master_switch_put` | CORE | P | `zxr_mixer_ready`, `zxr_set_volume` |
| 411-417 | `zxr_master_switch` | CORE | P | callbacks above |
| 419-430 | `zxr_gpio_command` | ZXR | C | `ZXR_GPIO_CTL`, `ZXR_GPIO_CMD_MASK`, `creative_ext_*` |
| 432-443 | `zxr_set_headphone_gain` | ZXR | C | `zxr_gpio_command`, `ZXR_HP_GAIN_PIN` |
| 447-451 | `zxr_acm_headphones_active` | ZXR | C | `chip->zxr.output/direct_hp` |
| 459-465 | `zxr_apply_headphone_load` | ZXR | C | `zxr_set_headphone_gain`, `hp_*` |
| 467-475 | `zxr_headphone_gain_notify` | ZXR | C | `chip->zxr.hp_gain_ctl` |
| 483-505 | `zxr_jack_sample_locked` | CORE | H | `zxr_read`; NID and sample timings from card |
| 508-525 | `zxr_jack_present_locked` | CORE | H | `zxr_jack_sample_locked`; card jack NID |
| 528-535 | `zxr_route_valid` | CORE | P | `chip->zxr.start_lock/infx_valid` |
| 537-545 | `zxr_output_valid` | CORE | P | `chip->zxr.mutex/start_lock` |
| 548-555 | `zxr_capture_xrun` | CORE | P | `capture_substream` |
| 557-568 | `zxr_capture_unprepare` | CORE | P | `zxr_capture_xrun`, `cap_format` |
| 579-601 | `creative_zxr_unbind_playback` | CORE | H | `zxr_direct_pin`, `zxr_write`, `zxr_stop_playback_route`; direct branch card hook |
| 603-661 | `creative_zxr_bind_playback` | CORE | H | `creative_zxr_unbind_playback`, `zxr_chip_verb/read/write`, `zxr_direct_pin`, `zxr_direct_clock/route`, `zxr_enable_*_pins` |
| 663-697 | `zxr_playback_stream_format_show` | CORE | P | `zxr_mixer_ready`, `zxr_read` |
| 698 | `DEFINE_SHOW_ATTRIBUTE(zxr_playback_stream_format)` | CORE | P | fops only |
| 714-726 | `zxr_dbg_read_verb` | CORE | P | none |
| 728-806 | `zxr_dbg_cmd_write` | CORE | H | `zxr_dbg_read_verb`; CAD range `ZXR_MAIN_CAD..ZXR_DBPRO_CAD` from card |
| 808-817 | `zxr_dbg_cmd_read` | CORE | P | `chip->dbg_result` |
| 819-823 | `zxr_dbg_cmd_fops` | CORE | P | callbacks |
| 827-848 | `zxr_dbg_node` | CORE | P | `zxr_read`, `zxr_power_is_d0` |
| 850-863 | `zxr_dbg_sd` | CORE | P | `creative_hda_read*` |
| 871-976 | `zxr_dbg_state_show` | CORE + ZXR | H | `zxr_dbg_node`, `zxr_dbg_sd`; family prints state, card appends pins/DBpro |
| 984-1033 | `zxr_dbg_jack_show` | ZXR | C | `zxr_jack_sample_locked`, ACM/rear pins |
| 1036-1049 | `zxr_debugfs_init` | CORE | P | fops; card `debugfs_add` optional |
| 1051-1085 | `zxr_apply_output` | CORE | H | `zxr_mute_pins`, `zxr_scp`, `zxr_outfx_bypass/restore/send_xbass`, `zxr_stop_playback_route`, `zxr_set_dsp_playback_ref`, card `select_output` |
| 1087-1097 | `zxr_output_info` | CORE | H | output names from `outputs[]` |
| 1099-1108 | `zxr_output_get` | CORE | P | `chip->zxr.output` |
| 1110-1228 | `zxr_output_put` | CORE | H | `zxr_mixer_ready`, `zxr_apply_output`, `creative_zxr_stop_playback/unbind_playback`, direct state |
| 1231 | `zxr_direct_output_names` | ZXR | C | Direct is ZxR-only today |
| 1233-1238 | `zxr_direct_output_info` | ZXR | C | names |
| 1240-1249 | `zxr_direct_output_get` | ZXR | C | `chip->zxr.direct_hp` |
| 1251-1305 | `zxr_direct_output_put` | ZXR | C | `zxr_mixer_ready`, `zxr_select_acm_hp/rca`, `zxr_enable_*` |
| 1307-1313 | `zxr_direct_output` | ZXR | C | callbacks |
| 1315-1321 | `zxr_output` | CORE | H | callback + output enum |
| 1329-1363 | `zxr_jack_get` | CORE | H | `zxr_jack_present_locked`, card jack cap |
| 1365-1371 | `zxr_headphone_jack` | CORE | H | callback; only registered when card has jack |
| 1381-1390 | `zxr_monitor_get` | CORE | P | `chip->zxr.monitor` |
| 1392-1425 | `zxr_monitor_put` | CORE | H | `zxr_mixer_ready`, `creative_zxr_recover_capture`, `zxr_monitor_apply`; card monitor cap |
| 1427-1433 | `zxr_monitor_control` | CORE | P | callbacks |
| 1444-1453 | `zxr_monitor_level_info` | CORE | P | none |
| 1455-1464 | `zxr_monitor_level_get` | CORE | P | state |
| 1466-1501 | `zxr_monitor_level_put` | CORE | P | `zxr_mixer_ready`, `zxr_monitor_apply/sync` |
| 1503-1509 | `zxr_monitor_level_control` | CORE | P | callbacks |
| 1511-1542 | `zxr_add_playback_controls` | CORE + ZXR | H | `zxr_add_outfx_controls`, `zxr_add_speaker_controls`, kctls; Direct/600 Ω only card |
| 1544-1556 | `zxr_headphone_gain_get` | ZXR | C | 600 Ω state |
| 1558-1638 | `zxr_headphone_gain_put` | ZXR | C | `zxr_acm_headphones_active`, `zxr_set_headphone_gain`, `zxr_set_volume` |
| 1640-1646 | `zxr_headphone_gain` | ZXR | C | callbacks |
| 1648-1656 | `zxr_mic_boost_info` | CORE | H | `ZXR_MIC_BOOST_MAX` from card |
| 1658-1669 | `zxr_mic_boost_get` | CORE | P | `chip->zxr.mic_boost` |
| 1671-1705 | `zxr_mic_boost_put` | CORE | P | `zxr_capture_unprepare`, `zxr_mixer_ready` |
| 1707-1715 | `zxr_capture_volume_info` | CORE | P | `ZXR_CAPTURE_ZERO_DB/MAX` |
| 1717-1729 | `zxr_capture_volume_get` | CORE | P | state |
| 1732-1760 | `zxr_capture_update` | CORE | H | `zxr_capture_unprepare`, `zxr_mixer_ready`, `zxr_set_capture` (seq) |
| 1762-1781 | `zxr_capture_volume_put` | CORE | P | `zxr_capture_update` |
| 1783-1794 | `zxr_capture_switch_get` | CORE | P | state |
| 1796-1810 | `zxr_capture_switch_put` | CORE | P | `zxr_capture_update` |
| 1827-1836 | `zxr_line_in_mute_get` | ZXR | C | DBpro line-in |
| 1838-1864 | `zxr_line_in_mute_put` | ZXR | C | `zxr_mixer_ready`, `creative_zxr_line_in_*` |
| 1868-1900 | `zxr_capture_controls[]` | CORE + ZXR | H | mic/capture kctls family; line-in mute card |
| 1902-1923 | `zxr_add_controls` | CORE + ZXR | H | `zxr_master_volume`, `zxr_capture_controls`, `zxr_infx_controls`, `zxr_headphone_gain` (card) |
| 1925-1937 | `creative_zxr_hold_reset` | CORE | P | `AZX_REG_GCTL`, `pci_dev_is_disconnected`; needs `creative_dma` release hook |
| 1939-1978 | `zxr_hda_start` | CORE | H | `creative_zxr_hold_reset`, `zxr_identify`; card identify |
| 1980-2125 | `zxr_bringup` | CORE | H | `zxr_hda_start`, `zxr_prepare_codec`, `creative_zxr_load_firmware`, `zxr_route_init`, `zxr_apply_output`, `zxr_set_pin_configs`, `zxr_monitor_sync`; card hooks |
| 2127-2216 | `zxr_shutdown` | CORE | H | `zxr_optical_shutdown`, `zxr_mute_pins`, `zxr_set_headphone_gain`, `zxr_line_in_restore`, `creative_zxr_hold_reset`; DBpro/600 Ω card |
| 2218-2220 | `zxr_ops` | ZXR | C | board ops table |
| 2222-2226 | `creative_board_zxr` | ZXR | C | board identity (`driver_id`, `family` already added) |

## 3. `zxr_pcm.c`

| Lines | Symbol | Target | Type | Depends / blocker |
| --- | --- | --- | --- | --- |
| 50-56 | `zxr_chmaps[]` | PCM | H | 5.1 order; card may differ |
| 58 | `zxr_ch_list[]` | PCM | P | 2,6 |
| 59-62 | `zxr_ch_constraint` | PCM | P | list |
| 64-81 | `zxr_pcm_hardware` | PCM | H | rates/formats from card profile |
| 87-95 | `zxr_pcm_path` | PCM | H | device numbers `ZXR_OPTICAL_PCM`/`ZXR_PASSTHROUGH_PCM` from card |
| 97-106 | `zxr_pcm_base` | PCM | H | `CREATIVE_OPT_STREAM_BASE`, card optical stream |
| 108-116 | `zxr_pcm_configured` | PCM | P | `chip->opt_format`, `chip->zxr.wuh_format` |
| 118-126 | `zxr_card_ready` | PCM | P | `creative_dead`, `unloading`, `suspended`, `dsp_done` |
| 128-133 | `zxr_pcm_ready` | PCM | H | `zxr_card_ready`, `zxr.optical_ready` |
| 135-143 | `zxr_pcm_format` | PCM | P | `zxr_pcm_configured`, `start_lock` |
| 146-159 | `zxr_rule_rate_by_ch` | PCM | H | `ZXR_RATE_MAX_6CH` from card |
| 161-173 | `zxr_rule_ch_by_rate` | PCM | H | same |
| 175-304 | `zxr_pcm_open` | PCM | H | `zxr_card_ready`, `zxr_optical_available`, `zxr_pcm_hardware`, rules; card device map |
| 306-341 | `zxr_pcm_close` | PCM | H | `zxr_pcm_path/ready`, optical/DBpro close hooks |
| 343-357 | `zxr_stop_sd` | PCM | P | `creative_sd_clear_run/wait_stopped` |
| 359-387 | `creative_zxr_stop_playback` | PCM | P | `zxr_stop_sd`, `zxr_pcm_format` |
| 389-399 | `zxr_adc_verb` | PCM | H | `ZXR_CAPTURE_NID`, `ZXR_WUH_ADC` from card |
| 401-419 | `zxr_pcm_fence` | PCM | P | `zxr_stop_sd`, `creative_zxr_hold_reset` |
| 424-472 | `zxr_retain_dma` | PCM | H | `zxr_pcm_path`, retained[path]; slot count from card |
| 474-488 | `creative_zxr_release_dma` | PCM | P | retained[] |
| 490-508 | `zxr_pcm_free_bdl` | PCM | P | `zxr_pcm_path` |
| 510-527 | `zxr_pcm_bdl` | PCM | P | `zxr_pcm_path` |
| 536-564 | `creative_zxr_bdl_fill` | PCM | P | generic BDL/period math; `cards/common/pcm.c:3182,3354` currently call it by name, so replace those with the `xcap_bdl_fill` op first |
| 566-573 | `zxr_bdl_entries` | PCM | P | `creative_zxr_bdl_fill` |
| 575-579 | `zxr_bdl_max` | PCM | P | none |
| 581-651 | `zxr_pcm_hw_params` | PCM | H | `zxr_bdl_*`, `zxr_pcm_base/fence/format/free_bdl`, `zxr_optical_available` |
| 653-689 | `zxr_pcm_hw_free` | PCM | H | `zxr_adc_verb`, `zxr_optical_error_locked`, `zxr_pcm_*`, `zxr_retain_dma` |
| 691-833 | `zxr_pcm_prepare` | PCM | H | `creative_zxr_bdl_fill`, `zxr_adc_verb`, `zxr_optical_setup`, `zxr_pcm_*`; card optical |
| 835-869 | `zxr_pcm_trigger` | PCM | P | `zxr_pcm_base/configured/ready`, `zxr_stop_sd` |
| 871-883 | `zxr_pcm_pointer` | PCM | P | `zxr_pcm_base/path` |
| 885-893 | `zxr_pcm_ops` | PCM | P | callbacks |
| 895-901 | `zxr_wuh_pcm_free` | PCM | P | `creative_xcap_pcm_free` |
| 903-934 | `zxr_wuh_pcm_init` | PCM | H | `zxr_chmaps`, `zxr_pcm_ops`; WUH device from card |
| 936-949 | `zxr_optical_available` | ZXR | C | DBpro codec 2/stream descriptor |
| 963-970 | `zxr_dbpro_input_available` | ZXR | C | `ZXR_XCAP_*`, descriptor base |
| 972-999 | `zxr_dbpro_capture_init` | ZXR | C | DBpro slots, xcap device numbers |
| 1001-1042 | `zxr_optical_pcm_init` | ZXR | C | DBpro optical PCM 4/5, `zxr_pcm_ops` |
| 1044-1081 | `creative_zxr_pcm_init` | PCM + ZXR | H | base PCM 0/1 + WUH; card adds optical/DBpro |
| 1083-1106 | `zxr_optical_clear_locked` | ZXR | C | DBpro codec/pin |
| 1108-1116 | `zxr_optical_error_locked` | ZXR | C | `zxr_optical_clear_locked` |
| 1118-1174 | `zxr_optical_setup` | ZXR | C | DBpro wake, S/PDIF verbs |
| 1176-1186 | `creative_zxr_optical_shutdown` | ZXR | C | `zxr_optical_clear_locked` |
| 1189-1202 | `zxr_xcaps[]` | ZXR | C | DBpro descriptors |
| 1205-1208 | `creative_zxr_xcap_desc` | ZXR | C | `zxr_xcaps` |

## 4. `zxr_seq.c`

| Lines | Symbol | Target | Type | Depends / blocker |
| --- | --- | --- | --- | --- |
| 6-20 | `zxr_bar2_init` | SEQ | H | BAR2 offsets; verify Z cards before family |
| 22-26 | `zxr_chip_status` | SEQ | P | `zxr_read` |
| 28-45 | `zxr_param` | SEQ | P | `zxr_chip_status` |
| 47-52 | `zxr_rate` | SEQ | P | `zxr_param` |
| 54-64 | `zxr_8051_write` | SEQ | P | `zxr_chip_verb` |
| 66-69 | `zxr_pll` | SEQ | P | `zxr_8051_write` |
| 71-82 | `zxr_set_output_pin` | SEQ | H | `zxr_write/read`; pin from card |
| 84-97 | `zxr_mute_pins` | SEQ | H | `zxr_set_output_pin`; card pin list |
| 104-111 | `zxr_force_amps_off` | ZXR | C | GPIO 0x002/0x003/0x005, front/ACM pins |
| 114-142 | `zxr_init_verbs` | SEQ | H | card may append/override |
| 155-165 | `zxr_pin_configs[]` | ZXR | C | ZxR INF pin defaults |
| 167-202 | `zxr_set_pin_configs` | SEQ | H | table + count from card |
| 204-242 | `zxr_set_clocks` | SEQ | H | ZxR PLL values; verify Z |
| 244-248 | `zxr_read_power` | SEQ | P | `zxr_read` |
| 250-253 | `zxr_power_is_d0` | SEQ | P | none |
| 255-286 | `zxr_log_codec_power` | SEQ | H | mic NID/ADC from card |
| 293-400 | `creative_zxr_prepare_capture` | SEQ | H | `zxr_log_codec_power`, `zxr_set_mic_boost`, `zxr_set_capture`, `zxr_apply_infx`, `zxr_monitor_sync`; mic profile |
| 402-468 | `zxr_wake_codec_node` | SEQ | P | `zxr_power_is_d0`; DBpro cad is card arg |
| 470-473 | `zxr_wake_node` | SEQ | P | `zxr_wake_codec_node` |
| 475-479 | `creative_zxr_wake_dbpro_node` | ZXR | C | DBpro cad |
| 481-486 | `zxr_wake_mic` | SEQ | P | `zxr_wake_node` |
| 488-497 | `zxr_require_group_d0` | SEQ | P | `zxr_read_power` |
| 499-509 | `zxr_wake_codec` | SEQ | P | `zxr_log_codec_power` |
| 519-536 | `zxr_pmr1` | ZXR | C | comment says ZxR-only PDSNS |
| 538-619 | `zxr_prepare_codec` | SEQ | H | `zxr_bar2_init`, `zxr_init_verbs`, `zxr_set_pin_configs`, `zxr_set_clocks`, `zxr_pmr1`, `zxr_wake_*`, `zxr_mute_pins` |
| 621-626 | `zxr_stream` | SEQ | P | `zxr_param` |
| 628-633 | `zxr_scp` | SEQ | P | `creative_dsp_scp_send` |
| 658-663 | `zxr_monitor_value` | SEQ | P | `monitor_level` |
| 665-672 | `zxr_monitor_write` | SEQ | P | `zxr_monitor_value`, `zxr_scp` |
| 675-693 | `zxr_monitor_apply` | SEQ | P | `zxr_monitor_write` |
| 701-720 | `zxr_monitor_sync` | SEQ | P | `zxr_monitor_apply` |
| 723-730 | `creative_zxr_monitor_sync` | SEQ | P | `zxr_monitor_sync` |
| 732-740 | `zxr_effect_scp` | SEQ | P | `zxr_scp` |
| 742-766 | `zxr_speaker_mute` | SEQ | P | `zxr_effect_scp` |
| 768-785 | `creative_zxr_prepare_wuh` | SEQ | P | `zxr_rate`, `zxr_scp`, `zxr_wake_node` |
| 787-800 | `zxr_release_wuh` | SEQ | P | `zxr_scp` etc. |
| 802-805 | `struct zxr_route_entry` | SEQ | P | route remap |
| 807-845 | `zxr_remap` | SEQ | P | `chip->replay_mutex`, router |
| 847-864 | `zxr_disable_dsp_dma` | SEQ | P | `zxr_scp` |
| 866-880 | `zxr_diag_chipio_read` | SEQ | P | `creative_dsp_chipio_read` |
| 882-925 | `zxr_log_stream_routes` | SEQ | P | `zxr_diag_chipio_read` |
| 927-955 | `zxr_log_mic_state` | SEQ | P | `zxr_diag_chipio_read`, `zxr_log_stream_routes` |
| 959-993 | `zxr_start_dsp_streams` | SEQ | H | `zxr_param`, `zxr_stream`, `zxr_set_dsp_playback_ref`; stream IDs from card |
| 995-1004 | `zxr_set_mic_boost` | SEQ | P | `zxr_write` |
| 1006-1024 | `zxr_set_capture` | SEQ | P | `zxr_scp` |
| 1038-1046 | `zxr_line_in_set_pin` | ZXR | C | DBpro cad/pin |
| 1048-1062 | `zxr_line_in_write` | ZXR | C | DBpro pin |
| 1064-1070 | `zxr_line_in_apply_locked` | ZXR | C | `zxr_line_in_write` |
| 1072-1081 | `creative_zxr_line_in_prepare` | ZXR | C | DBpro |
| 1083-1097 | `zxr_line_in_restore_locked` | ZXR | C | DBpro |
| 1099-1104 | `creative_zxr_line_in_restore` | ZXR | C | DBpro |
| 1106-1113 | `zxr_set_mic1_direct` | SEQ | P | `zxr_rate`, `zxr_scp` |
| 1115-1143 | `zxr_setup_mic` | SEQ | H | `zxr_param`, `zxr_scp`, `zxr_set_capture`, `zxr_set_mic1_direct`, `zxr_set_mic_boost`, `zxr_stream` |
| 1145-1163 | `creative_zxr_recover_capture` | SEQ | P | `zxr_require_group_d0`, `zxr_setup_mic`, `zxr_wake_mic` |
| 1166-1185 | `zxr_read_infx_status` | SEQ | P | `zxr_read` |
| 1187-1215 | `zxr_enable_infx` | SEQ | H | `zxr_param/rate/stream`, card CV cap |
| 1217-1250 | `zxr_setup_headphones` | ZXR | C | GPIO relay, ACM pin, 600 Ω |
| 1252-1275 | `zxr_select_rca` | ZXR | C | GPIO 0x005/0x103/0x102, DAC2PORT |
| 1277-1284 | `zxr_enable_rca_pins` | ZXR | C | front pin |
| 1293-1313 | `zxr_select_acm_hp` | ZXR | C | relay + 600 Ω |
| 1315-1318 | `zxr_enable_acm_hp_pins` | ZXR | C | ACM pin |
| 1322-1337 | `zxr_enable_speaker_pins` | ZXR | C | front/C-LFE/rear pins |
| 1339-1354 | `zxr_setup_speakers` | ZXR | C | RCA relay + outfx restore + pins |
| 1356-1359 | `zxr_setup_output` | ZXR | C | card output hook |
| 1361-1369 | stream/route/clock constants | SEQ | H | stream IDs/CP values from card |
| 1371-1378 | `zxr_check_idle_queue` | SEQ | P | router |
| 1380-1394 | `zxr_idle_stream_refs` | SEQ | P | router |
| 1396-1412 | `zxr_stop_playback_route` | SEQ | H | stream ID card |
| 1414-1474 | `zxr_set_dsp_playback_ref` | SEQ | H | stream 0x14/0x0c IDs card |
| 1476-1489 | `zxr_playback_route` | SEQ | H | CP/stream IDs card |
| 1491-1500 | `zxr_write_src_clock` | SEQ | P | ChipIO |
| 1502-1528 | `zxr_direct_clock` | ZXR | C | GPIO 0x104/0x004, direct clock |
| 1530-1581 | `zxr_direct_copy_routes` | ZXR | C | Direct router, stream IDs |
| 1583-1615 | `zxr_direct_route` | ZXR | C | rate/pair map |
| 1617-1633 | `zxr_processed_route` | SEQ | H | DAC/DSP route tables from card |
| 1635-1643 | `zxr_restore_processed_route` | SEQ | H | `zxr_direct_clock` if direct card; else family clock |
| 1645-1682 | `zxr_route_init` | SEQ | H | `zxr_mute_pins`, `zxr_set_mic1_direct`, `zxr_start_dsp_streams`, `zxr_processed_route`, `zxr_write_src_clock`, card GPIO |

## 5. `zxr_outfx.c`

| Lines | Symbol | Target | Type | Depends / blocker |
| --- | --- | --- | --- | --- |
| 6-10 | `enum zxr_outfx_type` | H | P | type used by params |
| 12-17 | `struct zxr_outfx_param` | FX | P | params table |
| 77-85 | `struct zxr_speaker_state` | H | P | z_state.outfx |
| 87-92 | `struct zxr_outfx_state` | H | P | z_state.outfx |
| 94-109 | `struct zxr_outfx` | H | P | state/kcontrols |
| 111-191 | `zxr_outfx_params[]` | FX | P | shared SBX/EQ map |
| 194-196 | `zxr_eq_scout[]` | FX | P | Scout |
| 198 | `zxr_sv_modes[]` | FX | P | Smart Volume |
| 200 | `zxr_spk_names[]` | FX | P | layouts |
| 201 | `zxr_spk_cfgs[]` | FX | P | DSP 0x80/0x04 values |
| 208-219 | `zxr_eq_curves[][11]` | FX | P | presets |
| 220-223 | `zxr_eq_names[]` | FX | P | presets |
| 228-240 | `zxr_outfx_ranges[]` | FX | P | control ranges |
| 242-273 | `zxr_outfx_init` | FX | H | defaults: output, speaker cfg, full range, X-Bass, delay |
| 275-284 | `zxr_eq_preset` | FX | P | curves |
| 286-289 | `zxr_outfx_on` | FX | P | none |
| 297-312 | `zxr_outfx_xbass_swap` | FX | P | state |
| 314-325 | `zxr_outfx_send_xbass` | FX | P | state |
| 331-340 | `zxr_speaker_config` | FX | P | `zxr_spk_cfgs` |
| 347-355 | `zxr_headphone_config` | FX | H | HP virtualization cap |
| 358-361 | `zxr_spk_has_lfe` | FX | P | speaker cfg |
| 368-374 | `zxr_spk_delay_val` | FX | H | `ZXR_SPK_DELAY_US` 220 -> card 198 on Z |
| 395-472 | `zxr_speaker_tuning` | FX | H | `zxr_spk_delay_val`, `zxr_spk_has_lfe`; base delay |
| 479-496 | `zxr_headphone_tuning` | FX | P | state |
| 499-507 | `zxr_speaker_ctl_apply` | FX | P | `zxr_speaker_tuning` |
| 516-541 | `zxr_outfx_scout_set` | FX | P | `zxr_eq_scout` |
| 544-554 | `zxr_outfx_notify_others` | FX | P | kcontrols |
| 557-577 | `zxr_outfx_switches` | FX | P | `zxr_outfx_on`, params |
| 579-584 | `zxr_outfx_bypass` | FX | P | `zxr_outfx_switches` |
| 589-652 | `zxr_outfx_apply` | FX | H | `zxr_speaker_config`, `zxr_speaker_tuning`, `zxr_headphone_*`, switch; output type card |
| 657-675 | `zxr_outfx_restore` | FX | H | apply/bypass/config |
| 678-688 | `zxr_spk_cfg_apply` | FX | P | config/tuning |
| 696-733 | `creative_zxr_spk_follow` | FX | P | `zxr_spk_cfg_apply`, `zxr_spk_names` |
| 735-754 | `zxr_outfx_info` | FX | P | tables |
| 756-799 | `zxr_outfx_get` | FX | P | params |
| 806-810 | `zxr_is_speaker_control` | FX | P | none |
| 812-865 | `zxr_speaker_put_locked` | FX | P | speaker apply/tuning |
| 867-1017 | `zxr_outfx_put` | FX | P | all effect helpers |
| 1019-1050 | `zxr_add_outfx_one` | FX | P | kctl |
| 1052-1063 | `zxr_add_outfx_controls` | FX | P | add one |
| 1069-1080 | `zxr_add_speaker_controls` | FX | P | add one |

## 6. `zxr_infx.c`

| Lines | Symbol | Target | Type | Depends / blocker |
| --- | --- | --- | --- | --- |
| 4-16 | CV/MicEQ request constants | FX | H | module 0x95; availability from card |
| 25-26 | `ZXR_MICEQ_GAIN_MIN/MAX` | FX | P | control range |
| 28-36 | `zxr_infx_defaults` | FX | H | defaults per card |
| 38-41 | `zxr_voice_switch` | FX | P | state |
| 43-47 | `zxr_voice_changed` | FX | P | state |
| 49-55 | `zxr_voice_param_changed` | FX | P | `zxr_voice_changed` |
| 57-81 | `zxr_voice_morph` | FX | P | voice helpers |
| 95-117 | `zxr_miceq_apply` | FX | H | `zxr_voice_changed/switch`; Mic EQ cap |
| 119-168 | `zxr_program_voice` | FX | P | miceq/voice helpers |
| 170-174 | `zxr_infx_reroute` | FX | P | `zxr_voice_changed` |
| 177-199 | `zxr_switch_infx` | FX | P | reroute/program |
| 201-253 | `zxr_apply_infx` | FX | H | reroute/switch; ADC binding and CV cap |
| 255-282 | `zxr_infx_range` | FX | P | enum |
| 284-309 | `zxr_infx_info` | FX | P | range |
| 311-325 | `zxr_infx_get` | FX | P | state |
| 327-381 | `zxr_infx_put` | FX | H | apply/range; card CV/monitor caps |
| 383-390 | `ZXR_INFX_CTL` macro | FX | P | control helper |
| 396-406 | `ZXR_INFX_DB_CTL` macro | FX | P | control helper |
| 408-436 | `zxr_infx_controls[]` | FX | H | available effects per card |

## 7. `zxr_dsp.c`

All four move to `CORE`; the private statics they use must first be exported
from `cards/common/dsp.c` (or wrapped).

| Lines | Symbol | Target | Type | Depends / blocker |
| --- | --- | --- | --- | --- |
| 11-12 | `ZXR_FIRMWARE`, `ZXR_DSP_READY_ADDR` | H | H | firmware name/marker per card |
| 20-48 | `zxr_dsp_start_main` | CORE | G | `dspio_send`, `creative_dsp_chipio_write`, `creative_dsp_prepare`, `dspxfr_image`, `dsp_set_run_state` (private) |
| 51-59 | `zxr_dsp_wait_ready` | CORE | G | `creative_dsp_chipio_read`, `read_poll_timeout` |
| 62-89 | `zxr_dsp_load_default` | CORE | G | `request_firmware_direct`, `fls_image_check` (private), start/wait |
| 91-94 | `creative_zxr_load_firmware` | CORE | G | wrapper; can become the `firmware` hook or disappear |

Generic exports needed: `creative_dsp_dspio_send()`,
`creative_dsp_fls_transfer()`, `creative_dsp_run_state()`, and either
`creative_dsp_image_check()` or a `creative_dsp_load_named(chip, name,
marker)` that packages the whole sequence. Without them this file must stay
in the `dsp.c` translation unit and cannot move to `z_core.c`.

## 7b. Macro inventory (every `#define`)

Targets: `H` family header, `ZXR` card header, `FX` `z_fx.c`, `SEQ` `z_seq.c`, `PCM` `z_pcm.c`, `CORE` `z_core.c`. Line is the `#define` line.

### `zxr_core.c`

| Line(s) | Macros | Target |
| --- | --- | --- |
| 13 | `ZXR_MAIN_CAD` | H |
| 14 | `ZXR_CODEC_ID` | H |
| 15-16 | `ZXR_CODEC_SUBSYS`, `ZXR_DBPRO_SUBSYS` | ZXR |
| 17-23 | `ZXR_FRONT_PIN`, `ZXR_REAR_HP_PIN`, `ZXR_ACM_HP_PIN`, `ZXR_CENTER_LFE_PIN`, `ZXR_REAR_SURR_PIN`, `ZXR_MIC_PIN`, `ZXR_DAC` | H |
| 24-26 | `ZXR_ACM_PIN_DAC`, `ZXR_REAR_DAC`, `ZXR_DIRECT_DAC` | H |
| 27-38 | `ZXR_DECODE_LOOP`, `ZXR_ADC`, `ZXR_WUH_PIN`, `ZXR_WUH_CONN`, `ZXR_SR_16`, `ZXR_SR_44_1`, `ZXR_SR_48`, `ZXR_SR_88_2`, `ZXR_SR_96`, `ZXR_SR_192`, `ZXR_ROUTE_WORDS`, `ZXR_VOLUME_MAX`, `ZXR_VOLUME_DEFAULT` | H |
| 39-41 | `ZXR_GPIO_CTL`, `ZXR_HP_GAIN_PIN`, `ZXR_GPIO_CMD_MASK` | ZXR |
| 49-56 | `ZXR_PIN_SENSE_PRESENT`, `ZXR_JACK_PIN`, `ZXR_JACK_SAMPLES`, `ZXR_JACK_SAMPLE_US`, `ZXR_JACK_SAMPLE_US_MAX`, `ZXR_JACK_CACHE_MS`, `ZXR_HEADPHONE_PIN_ON`, `ZXR_CAPTURE_ZERO_DB` | H |
| 57 | `ZXR_CAPTURE_MAX` | H |
| 58-59 | `ZXR_LINE_IN_ADC`, `ZXR_LINE_IN_PIN` | ZXR |
| 66 | `ZXR_LINE_IN_PIN_ON` | ZXR |
| 67 | `ZXR_MIC_BOOST_MAX` | H |

### `zxr_pcm.c`

| Line(s) | Macros | Target |
| --- | --- | --- |
| 9-10 | `ZXR_CAPTURE_NID`, `ZXR_DIRECT_PCM` | PCM/H |
| 11-13 | `ZXR_OPTICAL_PCM`, `ZXR_PASSTHROUGH_PCM`, `ZXR_OPTICAL_PIN` | ZXR |
| 31-33 | `ZXR_BDL_ENTRY_BYTES`, `ZXR_PERIOD_BYTES_MIN`, `ZXR_PERIOD_BYTES_STEP` | PCM |
| 36-38 | `ZXR_PERIOD_BYTES_MAX`, `ZXR_PERIODS_MAX`, `ZXR_BUFFER_BYTES_MAX` | PCM |
| 42-45 | `ZXR_CAP_PERIOD_BYTES_MAX`, `ZXR_CAP_PERIODS_MAX`, `ZXR_CAP_BUFFER_BYTES_MAX`, `ZXR_RATE_MAX_6CH` | PCM |

### `zxr_seq.c`

| Line(s) | Macros | Target |
| --- | --- | --- |
| 656 | `ZXR_MONITOR_OFF` | SEQ |
| 1361-1367 | `ZXR_PLAYBACK_STREAM`, `ZXR_DIRECT_REF_STREAM`, `ZXR_DSP_PLAYBACK_STREAM`, `ZXR_PLAYBACK_CP`, `ZXR_RCA_SRC_CP`, `ZXR_RCA_SRC_CTL`, `ZXR_SRC_CLOCK_96` | SEQ/H |
| 1368-1369 | `ZXR_SRC_CLOCK_192`, `ZXR_DIRECT_MAX_PAIRS` | ZXR |

### `zxr_outfx.c`

| Line(s) | Macros | Target |
| --- | --- | --- |
| 22-29 | `ZXR_EQ_SWITCH`, `ZXR_EQ_FIRST`, `ZXR_EQ_VALUES`, `ZXR_SBX_MASTER`, `ZXR_EQ_PRESET`, `ZXR_SPEAKER_CFG`, `ZXR_SCOUT` | FX |
| 45-64 | `ZXR_SPK_CHANNELS`, `ZXR_SPK_WIRE_CHANNELS`, `ZXR_SOUND_CM_S`, `ZXR_SPK_DELAY_US`, `ZXR_SPK_LVL_MIN`, `ZXR_SPK_LVL_MAX`, `ZXR_SPK_DIST_MAX`, `ZXR_SPK_XOVER_MIN`, `ZXR_SPK_XOVER_MAX`, `ZXR_SPK_XOVER_STEP`, `ZXR_SPK_XOVER_DEF`, `ZXR_SPK_LEVEL_FIRST`, `ZXR_SPK_DIST_FIRST`, `ZXR_SPK_REDIRECT`, `ZXR_SPK_XOVER`, `ZXR_SPK_FULL_FRONT`, `ZXR_SPK_FULL_REAR`, `ZXR_SPK_SUB_BOOST`, `ZXR_SPK_EQ` | FX; `ZXR_SPK_DELAY_US` is H (card 198/220) |
| 74-75 | `ZXR_SPK_POLARITY_FIRST`, `ZXR_OUTFX_CONTROLS` | FX |

### `zxr_infx.c`

| Line(s) | Macros | Target |
| --- | --- | --- |
| 4-16 | `ZXR_CV_MODULE`, `ZXR_CV_AEC`, `ZXR_CV_NR`, `ZXR_CV_NR_LEVEL`, `ZXR_CV_FOCUS`, `ZXR_CV_FOCUS_SETUP`, `ZXR_CV_FOCUS_WIDTH`, `ZXR_CV_MORPH`, `ZXR_CV_SVM`, `ZXR_CV_SVM_LEVEL`, `ZXR_CV_MICEQ`, `ZXR_CV_MICEQ_BAND0`, `ZXR_MICEQ_BANDS` | FX |
| 25-26 | `ZXR_MICEQ_GAIN_MIN`, `ZXR_MICEQ_GAIN_MAX` | FX |
| 383-390 | `ZXR_INFX_CTL` | FX |
| 396-406 | `ZXR_INFX_DB_CTL` | FX |

### `zxr_dsp.c`

| Line(s) | Macros | Target |
| --- | --- | --- |
| 11-12 | `ZXR_FIRMWARE`, `ZXR_DSP_READY_ADDR` | H (card profile) |

### `zxr.h`

| Line(s) | Macros | Target |
| --- | --- | --- |
| 6 | `__CREATIVE_ZXR_H` | ZXR (family guard `__CREATIVE_Z_H`) |
| 12-13 | `ZXR_CAPTURE_TAG`, `ZXR_WUH_ADC` | H |
| 16-17 | `CREATIVE_XCAP_WUH`, `CREATIVE_WUH_STREAM_IDX` | GEN (`cards/common/creative.h`) |
| 23-28 | `ZXR_DBPRO_CAD`, `ZXR_XCAP_OPTICAL_IN`, `ZXR_XCAP_LINE_IN`, `ZXR_OPTICAL_IN_PCM`, `ZXR_LINE_IN_PCM`, `CREATIVE_XCAP_SLOTS` | ZXR / GEN for `CREATIVE_XCAP_SLOTS` |

## 8. Safe extraction order

Each step ends with `make -j4` and a ZxR gate. “Gate A” =
`tests/zxr-acceptance.sh --read-only`; “Gate B” =
`tests/zxr-acceptance.sh --with-hardware --release-pipewire` plus
SBC/AudioMon test suites. Use Gate B after every step when the ZxR rig is
free; Gate A is the minimum for mechanical moves.

| Step | Move | Files | Gate |
| --- | --- | --- | --- |
| 0 | Save baseline: build, Gate B, `amixer -c ZxR scontrols` golden, `debugfs state` | — | baseline |
| 1 | Header/state split: `z.h`, `cards/z/zxr/zxr.h`; add `struct z_state` + `struct zxr_state`; rename `chip->zxr` to `chip->z` with card state pointer or helper | `zxr.h` | build + Gate A |
| 2 | Firmware policy: add the generic DSP exports, then move `zxr_dsp.c` to `z_core.c` as `z_dsp_load()`; keep ZxR firmware name/marker in card | `zxr_dsp.c` | build + Gate B |
| 3 | InFX: move `zxr_infx.c` block into `z_fx.c`; card keeps availability/defaults | `zxr_infx.c` | build + Gate A |
| 4 | OutFX: move `zxr_outfx.c` block into `z_fx.c`; card keeps delay/default profile | `zxr_outfx.c` | build + Gate B |
| 5 | PCM engine: move path/base/ready/format/rules/open/close/stop/fence/BDL/retain/hw/trigger/pointer/WUH to `z_pcm.c`; optical/DBpro stay in `zxr_pcm.c` | `zxr_pcm.c` | build + Gate B |
| 6 | Sequences: move verb/power/SCP/route/capture/mic helpers to `z_seq.c`; output router, Direct, DBpro, PMR1 stay in `zxr.c` | `zxr_seq.c` | build + Gate B |
| 7 | Core: move verbs/volume/master/jack/debugfs/output state machine/capture controls to `z_core.c`; identity/DBpro/600 Ω/Direct stay card | `zxr_core.c` | build + Gate B |
| 8 | Bring-up/shutdown orchestration + board ops: `z_bringup`, `z_shutdown`, `z_add_controls`, `z_add_playback_controls`, `z_debugfs`, `z_irq_streams`; card hooks for identity/pins/DBpro | `zxr_core.c` | full acceptance + SBC/AudioMon |

Rule inside a step: move leaf helpers first, then their callers; do not move
a function while it still calls a static left behind. Where a helper is
shared with a not-yet-moved caller, keep a temporary wrapper in the old
file and move the wrapper last.

### Function groups per step

| Step | Move these ranges/symbols | Leave behind |
| --- | --- | --- |
| 1 | `zxr.h:6-177`; state split as in §1 | no code move |
| 2 | `zxr_dsp.c:11-94` (`zxr_dsp_start_main`, `zxr_dsp_wait_ready`, `zxr_dsp_load_default`, `creative_zxr_load_firmware`) | ZxR firmware name/marker in `zxr.h` |
| 3 | `zxr_infx.c:4-436` (all CV/MicEQ helpers, controls) | `Z_CAP_CV`/defaults in card |
| 4 | `zxr_outfx.c:6-1080` (all SBX/EQ/Scout/speaker helpers; structs to `z.h`) | `ZXR_SPK_DELAY_US` 220, default output/speaker cfg |
| 5 | `zxr_pcm.c:9-934` and `1044-1081` (path/base/ready/rules/open/close/BDL/retain/hw/trigger/WUH/pcm_init base) | `936-1042` optical/DBpro, `1083-1208` DBpro optical |
| 6 | `zxr_seq.c:6-97`, `114-142`, `167-468`, `470-473`, `481-518`, `538-619`, `621-1024`, `1106-1215`, `1361-1412`, `1476-1500`, `1617-1643`, `1645-1682` (verbs, clocks, pin apply, power, capture/mic, SCP, monitor, routes, InFX enable) | `104-111` force_amps_off, `155-165` ZxR pin table, `519-536` PMR1, `475-479` DBpro wake, `1038-1104` DBpro line-in, `1217-1359` output router, `1414-1474` DSP ref stream IDs, `1502-1615` Direct |
| 7 | `zxr_core.c:81-102`, `247-417`, `483-568`, `663-976`, `1036-1049`, `1051-1228`, `1315-1321`, `1329-1363`, `1381-1509`, `1511-1542`, `1648-1810`, `1868-1923` (verbs, volume/master, jack, debugfs state, output state machine, monitor, capture controls) | `76-79` direct pin, `419-475` GPIO/600 Ω, `984-1033` jack debugfs, `1231-1313` Direct, `1544-1646` 600 Ω, `1827-1864` line-in, `1925-2226` bring-up/board |
| 8 | `zxr_core.c:1925-2226` (`hold_reset`, `hda_start`, `bringup`, `shutdown`, board ops) | card `identify`, `pin_configs`, DBpro/600 Ω hooks |

The ranges are the ctags ranges from §2-§7; move the whole symbol, not a
line slice that cuts a function.

## 9. Minimal family API

The current `struct z_card_desc` (`cards/z/z.h:22-28`) has only identity.
Commit 3 needs these fields (names are proposals; no code yet):

| Group | Fields | Consumers |
| --- | --- | --- |
| Identity | `id`, `pci_subsys`, `codec_ssid`, `name`, `driver_id` | `z_identify`, board selection |
| Codec | `main_cad`, `vendor_id`, `dbpro_cad`, `dbpro_ssid` | `zxr_codec_id/identify`, DBpro |
| Pins | `front_pin`, `hp_pin`, `rear_hp_pin`, `center_lfe_pin`, `rear_surr_pin`, `mic_pin`, `wuh_pin`, `wuh_adc`, `mic_adc`, `line_in_pin/adc`, `optical_out/in_pin` | output, capture, debugfs |
| DACs | `dacs[4]` (front, C/LFE, rear, direct), `dac_count` | volume, routes |
| GPIO | `gpio_ctl`, `gpio_cmd_mask`, `front_amp`, `surr_amp`, `hp_amp`, `hp_load_pin`, `hp_load_on/off`, `direct_96/192` | output switches |
| Output | `outputs` mask, `default_output`, `default_speaker_cfg`, `direct_capable`, `direct_pin` | `z_apply_output`, `z_output_*` |
| Rates | `pcm_rates`, `pcm_rate_max`, `sixch_rate_max`, `mic_rates`, `wuh_rates`, `optical_rates` | `zxr_pcm_open`, `hw_params` |
| PCM devices | `direct_device`, `optical_device`, `passthrough_device`, `wuh_device`, `xcap_desc[]`, `xcap_slots` | `zxr_pcm_*` |
| FX | `spk_delay_us`, `eq_scout`, `cv_caps`, `monitor_capable`, `scout_capable` | `z_fx.c` |
| Firmware | `firmware_name`, `dsp_ready_addr` | `z_dsp_load` |
| Hooks | `bringup`, `shutdown`, `suspend`, `resume`, `release`, `add_controls`, `add_playback_controls`, `debugfs_init`, `irq_init`, `irq_streams`, `identify`, `pin_configs`, `select_output`, `enable_pins`, `direct_route`, `optical_setup/clear/available`, `dbpro_ready`, `debugfs_state`, `add_pcm` | `z_core/z_pcm/z_seq` |

Function-group → API map:

| Moved group | Needs |
| --- | --- |
| `z_volume_*`, `z_apply_output` | `dacs[]`, `muted`, outputs, GPIO hook |
| `z_bind/unbind_playback` | `dacs[]`, direct hook, pin/enable hooks |
| `z_pcm_open/hw_params/prepare` | rate/device fields, optical hook, xcap descriptors |
| `zxr_bdl_fill` | device/period config only; export as family helper |
| `z_prepare_codec` | pin table hook, clock/PLL profile, DBpro hook |
| `z_route_init`, `z_processed_route` | route tables, stream IDs, CP values |
| `z_prepare_capture`, `z_setup_mic` | mic/wuh ADC, mic rates, CV caps |
| `z_fx_*` | `spk_delay_us`, default speaker config, effect caps |
| `z_dsp_load` | firmware name/marker, generic DSP exports |
| `z_debugfs` | pin lists, DBpro state, card name |

Use one board object per card with a small ops table; card ops call family
entry points and pass `const struct z_card_desc *`. No family file includes
a card `.c` except the unity-build include order in `z_family.c`.

## 10. Commit 2: exact root `creative_is_zxr()` sites

Current file `creative_core.c`; 18 sites. `Z` below means
`chip->board->family == CREATIVE_FAMILY_Z` (or the equivalent
`creative_has_op`).

| Line | Current | Becomes |
| --- | --- | --- |
| 3986 | `if (!creative_is_zxr(chip) && vlog_buf)` | `if (chip->board->family == CREATIVE_FAMILY_AE && vlog_buf)` (verblog is AE-only) |
| 4050 | `if (creative_is_zxr(chip)) zxr_bringup(); else creative_hw_bringup_retry()` | `if (creative_has_op(chip, bringup)) ret = chip->board->ops->bringup(chip); else ret = creative_hw_bringup_retry(chip, "probe");` |
| 4057 | `chip->dsp_done && (creative_is_zxr(chip) \|\| chip->hs_ok)` | `chip->dsp_done && (creative_has_op(chip, bringup) \|\| chip->hs_ok)` (or board flag `skip_hs`) |
| 4073 | `creative_is_zxr(chip) ? "SB-ZxR" : CREATIVE_DRV_NAME` | `chip->board->driver_id ?: CREATIVE_DRV_NAME` |
| 4086 | `if (creative_is_zxr(chip)) goto err_card;` (PCM init failure) | `if (Z && ret < 0) goto err_card;` (AE keeps its warn-only path) |
| 4090 | `if (creative_is_zxr(chip)) zxr_add_controls(); else ae_controls_add();` | `if (creative_has_op(chip, add_controls)) ret = ops->add_controls(chip); else ae_controls_add(chip);` |
| 4126 | `if (creative_is_zxr(chip)) { irq_registered = true; INTCTL global; }` | `if (creative_has_op(chip, irq_init)) { chip->z.irq_registered = true; write INTCTL global; } else ...` (or family flag) |
| 4151 | `if (creative_is_zxr(chip)) zxr_add_playback_controls();` | `if (creative_has_op(chip, add_playback_controls)) ret = ops->...;` |
| 4162 | `if (creative_is_zxr(chip)) { zxr_debugfs_init(); return 0; }` | `if (creative_has_op(chip, debugfs_init)) { ops->debugfs_init(chip); dev_info(... "%s: PCMs registered\n", board->name); return 0; }` |
| 4197 | `if (creative_is_zxr(chip) \|\| (chip->corb_buf && !card_gone)) win_shutdown();` | `if (creative_has_op(chip, shutdown) \|\| (chip->corb_buf && !chip->card_gone)) creative_win_shutdown(...)`; `creative_win_shutdown` dispatches `.shutdown` |
| 4248 | `if (!creative_is_zxr(chip)) { AE xcap/opt IRQ bits }` | `if (intsts & 0x1) creative_cap_irq(chip); if (creative_has_op(chip, irq_streams)) CREATIVE_CALL(chip, irq_streams, chip, intsts); else { AE xcap/opt bits }` |
| 4260 | `if (creative_is_zxr(chip)) { DBpro capture bits }` | delete; handled by `irq_streams` (card returns its stream mask) |
| 4271 | `(!creative_is_zxr(chip) \|\| optical_ready) && bit6` | `if (intsts & BIT(CREATIVE_OPT_STREAM_IDX)) creative_opt_irq(chip);`; the optical-ready gate moves into `irq_streams` |
| 4342 | `if (creative_is_zxr(chip)) { zxr_shutdown; return; }` | `if (creative_has_op(chip, shutdown)) { ops->shutdown(chip, why); return; }` |
| 4482 | same in `creative_shutdown()` | same replacement |
| 4523 | `if (creative_is_zxr(chip) && disconnected) { lock; release_dma; }` | `if (creative_has_op(chip, release) && disconnected) CREATIVE_CALL(chip, release, chip);` (card takes its own lock) |
| 4563 | `if (creative_is_zxr(chip)) { zxr_shutdown("suspend"); return 0; }` | `if (creative_has_op(chip, suspend)) { ops->suspend(chip); return 0; }` |
| 4595 | `if (creative_is_zxr(chip)) { ret = zxr_bringup(); ... }` | `if (creative_has_op(chip, resume)) { ret = ops->resume(chip); ... }` |

`creative_is_zxr()` itself (`cards/common/creative.h:593`) becomes a card
helper in `cards/z/zxr/`; common code uses family/ops only. Keep it in the
ZxR card file if useful, never in `cards/common/`.

### 11b. `creative_is_zxr()` inside the files being moved

These four checks would otherwise move into `z_fx.c`/`z_seq.c` and keep
asking “is this a ZxR?” from family code. Convert them to capability checks
when the surrounding function moves.

| File:line | Function | Becomes |
| --- | --- | --- |
| `zxr_outfx.c:352` | `zxr_headphone_config` | `if (!(z->caps & Z_CAP_HP_VIRT)) return -ENODEV;` |
| `zxr_outfx.c:405` | `zxr_speaker_tuning` | `if (!(z->caps & Z_CAP_SPK_SETUP)) return -ENODEV;` |
| `zxr_outfx.c:881` | `zxr_outfx_put` | `if (!z_fx_available(chip)) return -ENODEV;` (controls are only registered when available, so this can also be dropped) |
| `zxr_seq.c:725` | `creative_zxr_monitor_sync` | `if (!(z->caps & Z_CAP_MIC_MON)) return;` |

## 11. Commit 2: common `creative_is_zxr()` sites

These are not root but must be converted in the same commit, or
`cards/common/` still knows the ZxR.

| File:line | Current | Replacement |
| --- | --- | --- |
| `corb.c:43` | ring order if ZxR | board quirk `Q_RING_ORDER` |
| `corb.c:175` | INTCTL enable if not ZxR | `family == AE` (Z owns INTCTL in its bring-up) |
| `dsp.c:2423` | skip DSP run-state check if ZxR | board quirk `Q_DSP_HS_SKIP` |
| `dsp.c:2493` | load stream base if ZxR | board quirk/stream base field |
| `dsp.c:2617` | wait stop if ZxR | board quirk `Q_DSP_STOP_WAIT` |
| `dsp.c:2881` | strict status | board quirk `Q_DSP_STRICT` |
| `dsp.c:2890` | bind 0x15 if not ZxR | board quirk `Q_DSP_BIND_15` |
| `dsp.c:2898` | unbind on status | board quirk `Q_DSP_STRICT` |
| `dsp.c:2902` | allocate ports first if ZxR | board quirk `Q_DSP_PORT_FIRST` |
| `pcm.c:692` | strict SPDIF timeout | board quirk `Q_SPDIF_STRICT` |
| `pcm.c:734` | `creative_spdif_out_verb` strict return | same quirk |
| `pcm.c:750` | ZxR optical non-audio state | `ops->optical_nonaudio` or card hook |
| `pcm.c:766` | force unbind if ZxR | board quirk `Q_SPDIF_FORCE_UNBIND` |
| `pcm.c:772` | unbind before format | same quirk |
| `pcm.c:781` | unbind on stop | same quirk |
| `pcm.c:783` | clear DIG1 on stop | same quirk |
| `pcm.c:2585` | set stream type before prepare | board quirk `Q_SPDIF_TYPE_FIRST` |
| `pcm.c:2596` | skip apply on IEC958 put | same quirk |
| `pcm.c:2629` | rollback optical controls on error | `family == Z` or `ops->optical_control_rollback` |
| `pcm.c:3032` | ZxR xcap descriptor | `ops->xcap_desc(chip, i)` |
| `pcm.c:3043` | ZxR xcap device map | `ops->xcap_idx_for_device(chip, device)` |
| `pcm.c:3088` | ZxR open ready checks | `ops->xcap_ready(chip, i)` |
| `pcm.c:3122` | ZxR xcap period range | `ops->xcap_period_range(chip, i, hw)` |
| `pcm.c:3182` | ZxR BDL fit check | `ops->xcap_bdl_fits(chip, hw_params)` |
| `pcm.c:3208` | DBpro presence gate | `ops->xcap_present(chip, i)` |
| `pcm.c:3220` | DBpro line-in restore | `ops->xcap_release(chip, i)` |
| `pcm.c:3222` | DBpro input pin mute | `x->in_pin` / card descriptor |
| `pcm.c:3319` | ZxR xcap setup | `ops->xcap_setup(chip, x)` |
| `pcm.c:3354` | ZxR BDL fill | `ops->xcap_bdl_fill(...)` |
| `pcm.c:3601` | ZxR xcap buffer size | `ops->xcap_buffer_size(chip, i)` |
| `pcm.c:3843` | AE PCM base only if not ZxR | `family == AE` |

The board quirk flags can live in `struct creative_board` as a `u32 quirks`
field, or as small ops; either is acceptable as long as `cards/common/`
contains no `zxr_`/`ZXR_` symbol and no ZxR pointer comparison.

## 12. Unknowns / gates

- `zxr_monitor_*` (mic monitor) and `zxr_outfx` EQ curves are assumed
  family-shared; only ZxR hardware has proven them. Keep them in `z_fx.c`
  but gate the controls on `Z_CAP_MONITOR`/`Z_CAP_CV` until a Z card is
  measured.
- Direct Stereo (`direct_*`, `direct_clock`, `direct_route`) is ZxR-only.
  `04-hardware.md` §6/§9 lists the output switch/Direct path as ZxR-only
  and the Z/Zx/Z SE path as the `0xff010200` alternate DAC map with no
  Direct endpoint. Keep all Direct code in `cards/z/zxr/`.
- Z/Zx/Z SE static pin/DAC/GPIO data now exists in `04-hardware.md`
  §§4-6 (`0xff010200` map, GPIO `{0,1,2,4,5,7}`, main-codec optical,
  198 µs, front-panel/ACM), but it has not been run on hardware. Treat it
  as descriptor data with a `[?]` until M1-M3 pass; the code split can still
  use the fields.
- `zxr_bar2_init`, `zxr_set_clocks`, `zxr_init_verbs` are probably family
  (same CA0132), but only ZxR is verified; mark them `H` and allow a card
  override/append. `04-hardware.md` §1 lists the controller/CA0132/DSP as
  family-shared.
- 6-channel What U Hear on Z/Zx/Z SE is not separately measured;
  `04-hardware.md` §1 lists What U Hear as family-shared, but keep
  `Z_CAP_WUH_6CH` gated until a 6-channel capture runs on each card.
- Firmware: `04-hardware.md` §1 calls the DSP OS image family-shared, while
  `01-windows-packages.md` §7.4 finds a per-card image selector in
  `ctHda.sys`. Keep `firmware_name`/`dsp_ready_addr` in the descriptor and
  A/B the Z images against `ctefx.bin` on hardware; do not assume one image
  for all four cards.
- `0010` PCI subsystem is legacy Recon3D, not Z (`01` §3.3, `04` §2.1);
  it stays `OTHER` and is reachable only through an override.
- `04-hardware.md` §9 already proposes `CREATIVE_CAP_Z_600OHM`,
  `Z_SURROUND_RELAY`, `Z_MAIN_OPTICAL`, `Z_ALT_DACMAP`, `Z_HPAMP_SHDN`,
  `Z_FRONT_PANEL`, `Z_FP_DETECT`. Use those names, not the ad-hoc
  `Z_CAP_*` names in this document, when the descriptor is written.
- Numbers in this document are line numbers at `7fc3f98`; re-run the ctags
  command after each extraction step and adjust the next table before
  moving code.

## 13. Claim sources

- Line/range inventory: `ctags --output-format=json --fields=+ne -o -`
  over the seven files, 2026-12-06.
- Dependencies: token scan of each ctags function range plus manual reading
  of `cards/z/zxr/*.c` and `cards/common/{pcm,dsp,corb}.c`.
- Root sites: `grep -n 'creative_is_zxr' creative_core.c
  cards/common/*.c cards/common/*.h`.
- Existing board/family contract: `cards/z/z.h`, `cards/z/z_cards.c`,
  `cards/common/creative_board.h:122-138`, `7fc3f98`.
- Plan context: `docs/dev/reverse/05-z-family-plan.md` §§2-5.
- Shared vs card-only hardware, Direct/600 Ω/ACM/optical split:
  `docs/dev/reverse/04-hardware.md` §§1, 4-6, 9.
- Verb/trace status (all captures are ZxR, no Z/Zx/Z SE trace):
  `docs/dev/reverse/03-hda-verbs.md` §0.
