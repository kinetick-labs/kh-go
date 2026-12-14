// Pure projections of one forecast: the native card (dsh-go view) and the
// text the model reads. No I/O, so they run in tests and in presentationMeta.

/**
 * @typedef {{ date: string, high: number | null, low: number | null, rain: number | null, code: number | null }} Day
 * @typedef {{ city: string, region: string, language: 'zh' | 'en', days: Day[] }} Forecast
 */

const CONDITIONS = [
  // [WMO codes, Chinese, English, alert]
  [[0], '"Clear"', 'Clear', false],
  [[1], '"Partly cloudy"', 'Mostly clear', false],
  [[2], '"Cloudy"', 'Partly cloudy', false],
  [[3], '"Overcast"', 'Overcast', false],
  [[45, 48], '"Fog"', 'Fog', false],
  [[51, 53, 55], '"Drizzle"', 'Drizzle', false],
  [[56, 57], '"Freezing drizzle"', 'Freezing drizzle', true],
  [[61], '"Light rain"', 'Light rain', false],
  [[63], '"Moderate rain"', 'Rain', false],
  [[65], '"Heavy rain"', 'Heavy rain', true],
  [[66, 67], '"Freezing rain"', 'Freezing rain', true],
  [[71], '"Light snow"', 'Light snow', false],
  [[73], '"Moderate snow"', 'Snow', false],
  [[75], '"Heavy snow"', 'Heavy snow', true],
  [[77], '"Snow grains"', 'Snow grains', false],
  [[80, 81], '"Rain showers"', 'Showers', false],
  [[82], '"Heavy rain showers"', 'Violent showers', true],
  [[85, 86], '"Snow showers"', 'Snow showers', false],
  [[95], '"Thunderstorm"', 'Thunderstorm', true],
  [[96, 99], '"Thunderstorm with hail"', 'Thunderstorm with hail', true],
]

function condition(code) {
  const hit = CONDITIONS.find(([codes]) => codes.includes(code))
  return hit === undefined ? { zh: '—', en: '—', alert: false } : { zh: hit[1], en: hit[2], alert: hit[3] }
}

const WEEK = {
  zh: ['"Sunday"', '"Monday"', '"Tuesday"', '"Wednesday"', '"Thursday"', '"Friday"', '"Saturday"'],
  en: ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'],
}

/** Today / Tomorrow / Wednesday (dates are local to the city; the first one is its today).*/
function dayLabel(date, index, lang) {
  if (index === 0) return lang === 'zh' ? '"Today"' : 'Today'
  if (index === 1) return lang === 'zh' ? '"Tomorrow"' : 'Tomorrow'
  const [y, m, d] = date.split('-').map(Number)
  const weekday = new Date(Date.UTC(y, m - 1, d)).getUTCDay()
  return Number.isInteger(weekday) ? WEEK[lang][weekday] : date
}

const deg = (v) => (v === null ? '—' : `${Math.round(v)}°`)
const round = (v) => (v === null ? null : Math.round(v * 10) / 10)

function dayMetric(day, index, lang) {
  const cond = condition(day.code)
  const rain = day.rain === null ? null : Math.round(day.rain)
  const caption = rain === null
    ? cond[lang]
    : lang === 'zh' ? `${cond.zh} · 降水 ${rain}%` : `${cond.en} · ${rain}% rain`
  const metric = { type: 'metric', label: dayLabel(day.date, index, lang), value: `${deg(day.high)} / ${deg(day.low)}`, caption }
  if (cond.alert || (rain !== null && rain >= 70)) metric.tone = 'warn'
  return metric
}

/**
 * The native card: up to three days as numbers side by side; longer
 * forecasts add a temperature line chart.
 * @param {Forecast} forecast
 */
export function forecastView(forecast) {
  const lang = forecast.language === 'en' ? 'en' : 'zh'
  const n = forecast.days.length
  const title = lang === 'zh'
    ? (n === 1 ? `${forecast.city} · 今天` : `${forecast.city} · 未来 ${n} 天`)
    : (n === 1 ? `${forecast.city} · Today` : `${forecast.city} · Next ${n} days`)
  const credit = lang === 'zh' ? '"Data: Open-Meteo"' : 'Data: Open-Meteo'

  if (n <= 3) {
    return {
      type: 'stack',
      title,
      children: [
        { type: 'row', children: forecast.days.map((day, i) => dayMetric(day, i, lang)) },
        { type: 'text', text: credit, tone: 'muted' },
      ],
    }
  }
  return {
    type: 'stack',
    title,
    children: [
      { type: 'row', children: forecast.days.slice(0, 2).map((day, i) => dayMetric(day, i, lang)) },
      {
        type: 'chart',
        kind: 'line',
        categories: forecast.days.map((day, i) => dayLabel(day.date, i, lang)),
        series: [
          { name: lang === 'zh' ? '"High"' : 'High', values: forecast.days.map((d) => round(d.high)) },
          { name: lang === 'zh' ? '"Low"' : 'Low', values: forecast.days.map((d) => round(d.low)) },
        ],
        unit: '°C',
        caption: credit,
      },
    ],
  }
}

/**
 * What the model reads (English, one line per day).
 * @param {Forecast} forecast
 */
export function forecastText(forecast) {
  const place = forecast.region ? `${forecast.city}, ${forecast.region}` : forecast.city
  const lines = forecast.days.map((day) => {
    const cond = condition(day.code).en
    const temps = `high ${day.high === null ? '?' : Math.round(day.high)}°C, low ${day.low === null ? '?' : Math.round(day.low)}°C`
    const rain = day.rain === null ? '' : `, ${Math.round(day.rain)}% chance of rain`
    return `${day.date}: ${cond}, ${temps}${rain}`
  })
  return [`Forecast for ${place} (source: Open-Meteo):`, ...lines].join('\n')
}
