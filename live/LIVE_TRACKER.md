# FTMO plan — live demo tracker (all trial accounts combined)

Goal: ~2 months of live demo (30-40 trades), compared with the backtest (~$300/week per $100k on average,
very lumpy week to week). Bot results only are judged; manual trades listed separately.

## Accounts
| # | Account | Start | End | EA version | Notes |
|---|---|---|---|---|---|
| 1 | 1515206186 (Free Trial 2-Step $100k) | 5 Nov 2026 | 20 Nov 2026 (expired) | v1.10 -> v1.12 -> v1.13 | gold traded manually |
| 2 | 1515426414 (Free Trial 2-Step $100k) | 26 Nov 2026 (bot live 29 Nov) | ~10 Dec 2026 | v1.14 (gold in EA, improvements OFF) | own VPS from 29 Nov |

## Week by week (bot only, $ incl. commission/swap where known)
| Week | Account | News | Nasdaq | Gold | Bot total | Trades | Notes |
|---|---|---|---|---|---|---|---|
| 3-7 Nov | 1 | +515 | 0 | - | +515 | 5 | NFP 6 Nov: 4 of 5 legs won |
| 10-14 Nov | 1 | 0 | +233 | - | +233 | 2 | +1,367 / -1,134; CPI missed (MT5 calendar) -> fixed v1.12 |
| 17-21 Nov | 1 | 0 | 0 | - | 0 | 1 | CA CPI flat (-0.32); trial expired 20 Nov |
| 24-28 Nov | - | - | - | - | - | 0 | no live account (GDP 25 Nov z=3.1 would have traded) |

Manual (not bot): gold buy 9-12 Nov -2,085.

## Running total (bot)
After 3 weeks live: **+$748 before costs (~+$700 after)**, 8 trades.

## Replay check: what the rules would have done 3-27 Nov (live/replay_nov2026.py, Yahoo 5m prices, before costs)
| Week | News | Nasdaq | Gold | Total | vs live |
|---|---|---|---|---|---|
| 3-7 Nov | +65 | 0 | gold held from 3 Nov | +65 | live +515 came from NFP via old MT5 calendar (TV rules: NFP z=0.06, no trade) |
| 10-14 Nov | +2 | +414 (9 Nov +1.38R, 11 Nov -1R) | exit 13 Nov signal off: -662 | -246 | Nasdaq matches live; CPI (+134) and Home Sales (-131) missed live |
| 17-21 Nov | +10 | 0 | flat | +10 | matches (CA CPI) |
| 24-28 Nov | +151 (GDP) | +1,909 (27 Nov half-day, +1.74R) | flat | +2,060 | missed: no live account |
| **Total** | **+229** | **+2,323** | **-662** | **+1,890** | ~ +$470/week over 4 weeks |
Notes: NQ futures and FX spot, not FTMO prices; no spread/commission (news legs ~$3-4 each); 27 Nov was a US half day.
