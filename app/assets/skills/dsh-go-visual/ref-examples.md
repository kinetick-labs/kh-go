# Example cards

Each one has passed the app's parser check (with no warnings at all), so you can copy and adapt them. In a real reply, give the conclusion in a sentence or two before the card; replace the numbers with the user's real data and put estimates in `caption`.

## 1. Study · projectile demo (interactive card + plot)

The sliders change the angle and speed; the trajectory, landing point and the two numbers update on the spot. The curve is drawn only up to the landing point (the curve's own `x` domain).

```dsh-ui
{"v":2,"type":"stack","title":"Projectile motion: same speed, 45° travels farthest","data":{"speed":12,"deg":45},"calc":{"rad":"deg*pi/180","R":"speed^2*sin(2*rad)/9.8","H":"(speed*sin(rad))^2/19.6"},"children":[{"type":"row","children":[{"type":"metric","label":"Range","value":{"=":"R","suffix":" m","digits":1}},{"type":"metric","label":"Max height","value":{"=":"H","suffix":" m","digits":1}}]},{"type":"plot","x":[0,24],"y":[0,12],"fn":[{"fn":"x*tan(rad)-9.8*x^2/(2*speed^2*cos(rad)^2)","name":"Trajectory","x":[0,{"=":"R"}]}],"marks":[{"x":{"=":"R/2"},"y":{"=":"H"},"label":"Highest point"},{"x":{"=":"R"},"y":0,"label":"Landing point"}],"xLabel":"Distance m","yLabel":"Height m","caption":"Air resistance ignored; g = 9.8"},{"type":"slider","label":"Angle","bind":"deg","min":15,"max":75,"step":5,"unit":"°"},{"type":"slider","label":"Initial speed","bind":"speed","min":5,"max":15,"step":1,"unit":"m/s"}]}
```

## 2. Learning · Quiz (quiz)

Questions are graded right or wrong on the phone on the spot, without spending tokens; when there are multiple correct answers, write an array in `answer`.

```dsh-ui
{"v":2,"type":"stack","title":"Redox · Quiz","children":[{"type":"quiz","question":"Which of the following reactions is a redox reaction?","options":["CaCO₃ decomposes at high temperature","Zn + H₂SO₄ → ZnSO₄ + H₂↑","NaOH + HCl → NaCl + H₂O","CO₂ + H₂O → H₂CO₃"],"answer":1,"explain":"Zinc goes from oxidation state 0 to +2, hydrogen goes from +1 to 0: there is a change in oxidation state."},{"type":"quiz","question":"Which of the following substances often act as an **oxidizing agent** in reactions? (Select all that apply)","options":["O₂","KMnO₄","H₂","Concentrated H₂SO₄"],"answer":[0,1,3],"explain":"H₂ usually acts as a reducing agent."}]}
```

## 3. Study · check-in heatmap (static card)

The title is the conclusion; two or three numbers first, the heatmap after.

```dsh-ui
{"type":"stack","title":"22 hours studied over the last 6 weeks, less on weekends","children":[{"type":"row","children":[{"type":"metric","label":"Weekday average","value":"35 min"},{"type":"metric","label":"Weekend average","value":"22 min","tone":"warn"}]},{"type":"chart","kind":"heatmap","x":["Week 1","Week 2","Week 3","Week 4","Week 5","Week 6"],"y":["Mon","Tue","Wed","Thu","Fri","Sat","Sun"],"values":[[30,45,40,50,35,60],[20,0,35,40,30,45],[40,50,45,30,50,40],[0,30,20,45,40,35],[25,40,60,30,0,50],[0,0,90,0,60,0],[60,0,30,0,0,20]],"unit":"minutes"}]}
```

## 4. Personal finance · Mortgage calculator (interactive card)

Formulas are written in `calc` and evaluated in order; the ring chart's values are formulas too and change with the slider. The estimation basis is written in `caption`.

```dsh-ui
{"v":2,"type":"stack","title":"Mortgage payment","data":{"loan":100,"rate":3.1,"years":"30"},"calc":{"r":"rate/1200","n":"years*12","k":"(1+r)^n","pay":"loan*10000*r*k/(k-1)","interest":"pay*n-loan*10000"},"children":[{"type":"row","children":[{"type":"metric","label":"Monthly payment","value":{"=":"pay","prefix":"¥","digits":0},"caption":"Equal monthly installments, estimate"},{"type":"metric","label":"Total interest","value":{"=":"interest","prefix":"¥","digits":0}}]},{"type":"chart","kind":"donut","categories":["Principal","Interest"],"series":[{"values":[{"=":"loan*10000"},{"=":"interest"}]}],"unit":"CNY"},{"type":"slider","label":"Loan","bind":"loan","min":10,"max":300,"step":10,"unit":"10k"},{"type":"slider","label":"Annual rate","bind":"rate","min":2.5,"max":5,"step":0.05,"unit":"%"},{"type":"segmented","label":"Term","bind":"years","options":[{"label":"10 years","value":"10"},{"label":"20 years","value":"20"},{"label":"30 years","value":"30"}]}]}
```

## 5. Finances · Monthly spending (static card)

A donut chart carries a single series whose slices add up to the whole; if there is only one point worth flagging, use a single `callout`.

```dsh-ui
{"type":"stack","title":"November spending ¥6,240","children":[{"type":"chart","kind":"donut","categories":["Rent","Dining","Transport","Shopping","Other"],"series":[{"values":[2800,1650,420,870,500]}],"unit":"yuan","caption":"From the bill you exported, transfers removed"},{"type":"callout","tone":"warn","text":"Dining is ¥460 more than October, mainly takeout."}]}
```

## 6. Fitness · Interval training (timer + checklist)

The timer and checklist only work on the phone and won't send you messages.

```dsh-ui
{"v":2,"type":"stack","title":"HIIT: 4 exercises × 4 rounds","children":[{"type":"text","text":"40 seconds per exercise, 20 seconds rest; check off each one as you finish."},{"type":"timer","label":"40-second set","seconds":40},{"type":"checklist","label":"Exercises","items":["Jumping jacks",{"label":"Squats","detail":"Keep knees aligned with toes"},"Push-ups","Mountain climbers"]}]}
```

## 7. Fitness · Fitness test comparison (radar)

Several dimensions on the same scale, compared across two sessions; the title calls out the one with the biggest change.

```dsh-ui
{"type":"stack","title":"Three-month fitness test: core improved the most","children":[{"type":"chart","kind":"radar","categories":["Endurance","Strength","Flexibility","Speed","Core"],"series":[{"name":"September","values":[62,55,40,58,50]},{"name":"December","values":[74,63,46,60,68]}],"max":100,"caption":"Fitness test scores converted to a 100-point scale"}]}
```

## 8. Travel · Let the user choose after comparing options (compare + options)

The title gives the recommendation first; put `options` last, and end the turn once this card is written.

```dsh-ui
{"type":"stack","title":"Shanghai → Hangzhou: high-speed rail is easiest","children":[{"type":"compare","items":[{"title":"High-speed rail","badge":"Recommended","rows":[["Door-to-door","about 1.5 hours"],["One-way","about ¥73"],["On-time","High"]]},{"title":"Driving","rows":[["Door-to-door","2–3 hours"],["One-way","about ¥250 (fuel + tolls)"],["On-time","Depends on traffic"]]},{"title":"Bus","rows":[["Door-to-door","about 3 hours"],["One-way","about ¥68"],["On-time","Average"]]}]},{"type":"options","id":"trip","options":[{"label":"High-speed rail","description":"Check tomorrow morning's trains for me"},{"label":"Driving","description":"Plan the route and parking"},{"label":"Compare again"}],"freetext":"Something else"}]}
```

## 9. Work report · Quarterly operations (metric + bar-line combo)

Three numbers in a row carry the conclusion: revenue is the bars, gross margin is the line on the right axis.

```dsh-ui
{"type":"stack","title":"Q3 revenue ¥12.8M, +12% QoQ","children":[{"type":"row","children":[{"type":"metric","label":"Revenue","value":"¥12.8M","tone":"good","caption":"+12% QoQ"},{"type":"metric","label":"Gross margin","value":"41.5%","caption":"−1.2 pt QoQ"},{"type":"metric","label":"New customers","value":"3,420"}]},{"type":"chart","kind":"bar","categories":["Jul","Aug","Sep"],"series":[{"name":"Revenue","values":[392,418,470]},{"name":"Gross margin","kind":"line","axis":"right","values":[42.3,41.8,40.6]}],"unit":"¥10k","unitRight":"%","caption":"September data through Sep 28"}]}
```

## 10. Life tools · Group meal sign-up (form)

The root node is directly `form`; only when the user taps Submit is it sent back as "Submit: date=...; time slot=...". The form goes at the end of the reply.

```dsh-ui
{"v":2,"type":"form","title":"Team dinner: set time and cuisine","submitLabel":"Let me arrange it","data":{"people":8,"slot":"Dinner"},"children":[{"type":"date","label":"Date","bind":"day","required":true},{"type":"segmented","label":"Time slot","bind":"slot","options":["Lunch","Dinner"]},{"type":"stepper","label":"Number of people","bind":"people","min":2,"max":30},{"type":"chips","label":"Cuisine","bind":"taste","multi":true,"options":["Sichuan","Cantonese","Japanese","Hot pot","Western"]},{"type":"textField","label":"Dietary restrictions","bind":"avoid","placeholder":"Leave blank if none"}]}
```
