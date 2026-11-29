"""Replay the FTMO plan rules over 3-27 Nov 2026 on real prices (Yahoo 5-minute bars), to compare with the
live demo and to see what the missed trades would have done. Approximations (stated in the output):
- News: FX spot from Yahoo (=X), gold = GC futures; entry at the open of the bar starting release+5 min,
  exit at the open of the bar starting release+65 min; stop 0.4 daily-vol, break-even after +1R, conservative
  intrabar order; size = 0.15% of $100k per 1 daily-vol move per unit. No spread/commission.
- Nasdaq: NQ futures (NQ=F) instead of US100.cash; M15 bars built from 5m; RSI14/ATR14 Wilder; signal bar starts
  11:30-13:29 NY and closes with RSI > 70; buy next bar open; stop 1 ATR, target 3 ATR; flat 15:55 NY; 1.1% risk.
- Gold: the EA's daily 2-of-3 signal (Yahoo DXY + TIP adjusted, CFTC COT) checked each evening; entry next
  session; 5% stop + 10% trail; re-entry only after a fresh signal; GC futures prices.
"""
import json, re, urllib.request
import numpy as np, pandas as pd

UA = {"User-Agent": "Mozilla/5.0"}
START, END = pd.Timestamp("2026-11-03", tz="UTC"), pd.Timestamp("2026-11-28", tz="UTC")


def get(url, hdr=UA):
    return json.load(urllib.request.urlopen(urllib.request.Request(url, headers=hdr), timeout=60))


def yahoo_5m(sym):
    j = get(f"https://query1.finance.yahoo.com/v8/finance/chart/{sym}?range=60d&interval=5m")["chart"]["result"][0]
    q = j["indicators"]["quote"][0]
    df = pd.DataFrame({k: q[k] for k in ("open", "high", "low", "close")},
                      index=pd.to_datetime(j["timestamp"], unit="s", utc=True)).dropna()
    return df


def yahoo_daily(sym, rng="2y", adj=True):
    j = get(f"https://query1.finance.yahoo.com/v8/finance/chart/{sym}?range={rng}&interval=1d")["chart"]["result"][0]
    off = j["meta"]["gmtoffset"]
    d = pd.to_datetime(np.array(j["timestamp"]) + off, unit="s").normalize()
    v = j["indicators"]["adjclose"][0]["adjclose"] if adj and "adjclose" in j["indicators"] else j["indicators"]["quote"][0]["close"]
    return pd.Series(v, index=d).dropna()


def ny(ts):
    return ts.tz_convert("America/New_York")


# ---------------------------------------------------------------- NEWS
ea = open("/home/claude/etf-bot-/deploy/pineconnector/3_FTMO_Plan_EA.mq5").read()
keys = re.findall(r'"((?:US|CA)\|[^"]*)"', ea.split("g_sdKey[] = {")[1].split("};")[0])
vals = [float(x) for x in ea.split("g_sdVal[] = {")[1].split("};")[0].split(",")]
SD = dict(zip(keys, vals))
cal = get("https://economic-calendar.tradingview.com/events?from=2026-11-02T00:00:00.000Z&to=2026-11-28T00:00:00.000Z&countries=US,CA",
          {"Origin": "https://www.tradingview.com", "User-Agent": "Mozilla/5.0"})
cal = cal.get("result", cal)
rel = []
for e in cal:
    if e.get("importance") != 1 or e.get("actual") is None or e.get("forecast") is None:
        continue
    t = e["title"].replace(",", " ")
    if any(x in t for x in ("Crude", "Gasoline", "Natural Gas", "EIA")):
        continue
    sd = SD.get(f"{e['country']}|{t}")
    if not sd:
        continue
    z = (float(e["actual"]) - float(e["forecast"])) / sd
    if "Unemployment Rate" in t or "Jobless Claims" in t:
        z = -z
    rel.append(dict(time=pd.Timestamp(e["date"]).tz_convert("UTC"), cur="USD" if e["country"] == "US" else "CAD",
                    title=t, a=e["actual"], f=e["forecast"], z=z))
rel = pd.DataFrame(rel).sort_values("time")
INST = [("EURUSD", "EURUSD=X", -1), ("GBPUSD", "GBPUSD=X", -1), ("AUDUSD", "AUDUSD=X", -1),
        ("USDJPY", "JPY=X", +1), ("USDCAD", "CAD=X", +1), ("XAUUSD", "GC=F", -1)]
bars = {n: yahoo_5m(s) for n, s, _ in INST}
dly = {n: yahoo_daily(s, "6mo", adj=False) for n, s, _ in INST}

news_rows = []
for t, g in rel.groupby("time"):
    if not (START <= t < END):
        continue
    big = g[g.z.abs() > 0.5]
    kU = int(np.sign(big[big.cur == "USD"].z).sum())
    kC = int(np.sign(big[big.cur == "CAD"].z).sum())
    desc = "; ".join(f"{r.cur} {r.title} z={r.z:+.2f}" for r in g.itertuples())
    if kU == 0 and kC == 0:
        news_rows.append(dict(time=t, releases=desc, sym="-", dir=0, pnl=0.0, note="no trade (too small / cancel out)"))
        continue
    for name, sym, orient in INST:
        k = kU - kC if name == "USDCAD" else orient * kU
        if k == 0:
            continue
        b = bars[name]
        d = dly[name]
        d = d[d.index < t.tz_convert(None).normalize()]
        r = d.pct_change().dropna().iloc[-20:]
        dvol = r.std()
        ent_t, ext_t = t + pd.Timedelta(minutes=5), t + pd.Timedelta(minutes=65)
        seg = b[(b.index >= ent_t) & (b.index < ext_t)]
        after = b[b.index >= ext_t]
        if len(seg) == 0 or len(after) == 0:
            news_rows.append(dict(time=t, releases=desc, sym=name, dir=np.sign(k), pnl=np.nan, note="no price data"))
            continue
        dirn = int(np.sign(k)); units = abs(k)
        e0 = seg.open.iloc[0]
        R = 0.4 * dvol * e0
        stop = e0 - dirn * R
        be = False; out = None
        for _, x in seg.iterrows():
            adverse = x.low if dirn > 0 else x.high
            fav = x.high if dirn > 0 else x.low
            if (dirn > 0 and adverse <= stop) or (dirn < 0 and adverse >= stop):
                out = stop; break
            if not be and dirn * (fav - e0) >= R:
                be = True; stop = e0
        if out is None:
            out = after.open.iloc[0]
        ret = dirn * (out / e0 - 1)
        pnl = 100000 * 0.0015 * units * ret / dvol
        news_rows.append(dict(time=t, releases=desc, sym=name, dir=dirn, pnl=pnl, note=f"units {units}"))
news = pd.DataFrame(news_rows)

# ---------------------------------------------------------------- NASDAQ
nq = yahoo_5m("NQ=F")
m15 = nq.resample("15min", label="left", closed="left").agg({"open": "first", "high": "max", "low": "min", "close": "last"}).dropna()
d = m15.close.diff()
up = d.clip(lower=0).ewm(alpha=1 / 14, adjust=False).mean(); dn = (-d.clip(upper=0)).ewm(alpha=1 / 14, adjust=False).mean()
m15["rsi"] = 100 - 100 / (1 + up / dn)
tr = pd.concat([m15.high - m15.low, (m15.high - m15.close.shift()).abs(), (m15.low - m15.close.shift()).abs()], axis=1).max(axis=1)
m15["atr"] = tr.ewm(alpha=1 / 14, adjust=False).mean()
nas_rows = []
done_days = set()
for ts, x in m15.iterrows():
    if not (START <= ts < END):
        continue
    nt = ny(ts); mins = nt.hour * 60 + nt.minute
    if mins < 11 * 60 + 30 or mins >= 13 * 60 + 30 or nt.date() in done_days or x.rsi <= 70:
        continue
    done_days.add(nt.date())
    ent_t = ts + pd.Timedelta(minutes=15)
    flat = pd.Timestamp(nt.date(), tz="America/New_York") + pd.Timedelta(hours=15, minutes=55)
    seg = nq[(nq.index >= ent_t) & (nq.index < flat.tz_convert("UTC"))]
    if len(seg) == 0:
        continue
    e0 = seg.open.iloc[0]; R = x.atr
    sl, tp = e0 - R, e0 + 3 * R
    res, why = None, "15:55 flat"
    for _, b in seg.iterrows():
        if b.low <= sl: res, why = -1.0, "stop"; break
        if b.high >= tp: res, why = 3.0, "target"; break
    if res is None:
        res = (seg.close.iloc[-1] - e0) / R
    nas_rows.append(dict(day=str(nt.date()), signal_ny=nt.strftime("%H:%M"), rsi=round(x.rsi, 1), R=round(res, 2), exit=why,
                         pnl=round(res * 1100, 0)))
nas = pd.DataFrame(nas_rows)

# ---------------------------------------------------------------- GOLD
dxy = yahoo_daily("DX-Y.NYB"); tip = yahoo_daily("TIP")
u = ("https://publicreporting.cftc.gov/resource/72hh-3qpy.json?$select=report_date_as_yyyy_mm_dd,m_money_positions_long_all,"
     "m_money_positions_short_all,open_interest_all&cftc_contract_market_code=088691&$order=report_date_as_yyyy_mm_dd%20DESC&$limit=300")
c = pd.DataFrame(get(u))
for k in ("m_money_positions_long_all", "m_money_positions_short_all", "open_interest_all"):
    c[k] = pd.to_numeric(c[k])
c["d"] = pd.to_datetime(c.report_date_as_yyyy_mm_dd); c = c.sort_values("d").drop_duplicates("d")
cot = pd.Series(((c.m_money_positions_long_all - c.m_money_positions_short_all) / c.open_interest_all).values, index=pd.DatetimeIndex(c.d.values))


def gold_sig(sig_date):
    cut = sig_date - pd.Timedelta(days=1)
    x = dxy[dxy.index <= cut]; t_ = tip[tip.index <= cut]
    v1 = x.iloc[-1] < x.iloc[-50:].mean(); v2 = t_.iloc[-1] / t_.iloc[-21] - 1 > 0
    cc = cot[cot.index + pd.Timedelta(days=6) <= sig_date]; w = cc.iloc[-156:]
    v3 = (len(w) >= 52) and ((w.iloc[:-1] < w.iloc[-1]).mean() < 0.70)
    return int(v1) + int(v2) + int(v3), v1, v2, v3


gc = bars["XAUUSD"]
gcd = dly["XAUUSD"]
gold_rows, pos, armed = [], None, True
for day in pd.bdate_range("2026-11-03", "2026-11-27"):
    votes, v1, v2, v3 = gold_sig(day)
    on = votes >= 2
    gold_rows.append(dict(date=str(day.date()), dollar=v1, tip=v2, cot=v3, votes=votes, signal="LONG" if on else "FLAT"))
day_sig = pd.DataFrame(gold_rows)
trades = []
for i, r in day_sig.iterrows():
    day = pd.Timestamp(r.date, tz="UTC")
    seg = gc[(gc.index >= day) & (gc.index < day + pd.Timedelta(days=1))]
    if pos is not None and len(seg):
        for ts, b in seg.iterrows():
            pos["hi"] = max(pos["hi"], b.high)
            stop = max(pos["e"] * 0.95, pos["hi"] * 0.90)
            if b.low <= stop:
                trades.append(dict(entry=pos["d"], exit=str(ts.date()), why="stop", ret=stop / pos["e"] - 1, expo=pos["x"]))
                pos, armed = None, False
                break
    if r.signal == "FLAT":
        armed = True
        if pos is not None and len(seg):
            ex = seg.close.iloc[-1]
            trades.append(dict(entry=pos["d"], exit=r.date, why="signal off", ret=ex / pos["e"] - 1, expo=pos["x"]))
            pos = None
    elif pos is None and armed and len(seg):
        rr = gcd[gcd.index < day.tz_convert(None)].pct_change().dropna().iloc[-20:]
        vol = rr.std() * np.sqrt(252)
        expo = 0.75 * min(1.5, 0.10 / vol)
        pos = dict(d=r.date, e=seg.open.iloc[0], hi=seg.open.iloc[0], x=expo)
if pos is not None:
    last = gc.close.iloc[-1]
    trades.append(dict(entry=pos["d"], exit="open", why="still open", ret=last / pos["e"] - 1, expo=pos["x"]))
gold = pd.DataFrame(trades)
if len(gold):
    gold["pnl"] = (gold.ret * gold.expo * 100000).round(0)

# ---------------------------------------------------------------- REPORT
pd.set_option("display.width", 250); pd.set_option("display.max_colwidth", 120)
print("NEWS releases and trades")
print(news.assign(time=news.time.dt.strftime("%d %b %H:%M"), pnl=news.pnl.round(0)).to_string(index=False))
print("\nNASDAQ trades (NQ futures)")
print(nas.to_string(index=False) if len(nas) else "none")
print("\nGOLD daily signal"); print(day_sig.to_string(index=False))
print("\nGOLD trades"); print(gold.to_string(index=False) if len(gold) else "none")
wk = lambda s: pd.to_datetime(s).dt.to_period("W-FRI") if len(s) else s  # noqa
summ = pd.DataFrame({
    "news": news.dropna(subset=["pnl"]).groupby(news.time.dt.tz_convert(None).dt.to_period("W-FRI")).pnl.sum(),
    "nasdaq": nas.groupby(pd.to_datetime(nas.day).dt.to_period("W-FRI")).pnl.sum() if len(nas) else pd.Series(dtype=float),
}).fillna(0)
summ["total_ex_gold"] = summ.sum(axis=1)
print("\nWEEKLY (news + nasdaq, $ per $100k, before costs)"); print(summ.round(0).to_string())
print(f"\nTOTAL news {news.pnl.sum():+.0f}, nasdaq {nas.pnl.sum() if len(nas) else 0:+.0f}, gold {gold.pnl.sum() if len(gold) else 0:+.0f}")
