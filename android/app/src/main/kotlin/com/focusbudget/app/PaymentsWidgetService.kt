package com.focusbudget.app

import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONArray
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import java.util.concurrent.TimeUnit

/** Feeds the scrollable "A pagar" list of the home-screen widget. */
class PaymentsWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory = PaymentsFactory(applicationContext)
}

private class Payment(
    val title: String,
    val amount: String,
    val due: String,
    val isCard: Boolean,
    val isEstimate: Boolean,
)

private class PaymentsFactory(private val context: Context) : RemoteViewsService.RemoteViewsFactory {
    private var items: List<Payment> = emptyList()

    private val red = Color.parseColor("#FFF0716A")
    private val yellow = Color.parseColor("#FFF0B44C")
    private val muted = Color.parseColor("#FF63727A")

    override fun onCreate() {}
    override fun onDestroy() { items = emptyList() }

    override fun onDataSetChanged() {
        items = try {
            val raw = HomeWidgetPlugin.getData(context).getString("payments_json", "[]") ?: "[]"
            val arr = JSONArray(raw)
            (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                Payment(
                    title = o.optString("t"),
                    amount = o.optString("a"),
                    due = o.optString("d"),
                    isCard = o.optBoolean("c"),
                    isEstimate = o.optBoolean("e"),
                )
            }
        } catch (e: Exception) {
            emptyList()
        }
    }

    override fun getCount(): Int = items.size
    override fun getLoadingView(): RemoteViews? = null
    override fun getViewTypeCount(): Int = 1
    override fun getItemId(position: Int): Long = position.toLong()
    override fun hasStableIds(): Boolean = false

    override fun getViewAt(position: Int): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_pay_item)
        val p = items.getOrNull(position) ?: return views
        val days = daysUntil(p.due)

        val iso = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        val dayMonth = SimpleDateFormat("dd/MM", Locale("pt", "BR"))
        val weekday = SimpleDateFormat("EEE", Locale("pt", "BR"))
        val date = try { iso.parse(p.due) } catch (e: Exception) { null }
        views.setTextViewText(R.id.pay_date, if (date != null) dayMonth.format(date) else p.due)
        views.setTextViewText(R.id.pay_weekday, if (date != null) weekday.format(date).replace(".", "") else "")
        views.setInt(
            R.id.pay_chip, "setBackgroundResource",
            when {
                days == null -> R.drawable.widget_chip_neutral
                days <= 2 -> R.drawable.widget_chip_danger
                days <= 7 -> R.drawable.widget_chip_warning
                else -> R.drawable.widget_chip_neutral
            }
        )

        views.setTextViewText(R.id.pay_title, p.title + if (p.isEstimate) " (aberta)" else "")
        val label = when {
            days == null -> ""
            days < -1 -> "Atrasada há ${-days} dias"
            days == -1 -> "Venceu ontem"
            days == 0 -> "Vence HOJE"
            days == 1 -> "Vence amanhã"
            else -> "Em $days dias"
        } + if (p.isCard) " · fatura" else ""
        views.setTextViewText(R.id.pay_when, label)
        views.setTextColor(
            R.id.pay_when,
            when {
                days == null -> muted
                days <= 2 -> red
                days <= 7 -> yellow
                else -> muted
            }
        )
        views.setTextViewText(R.id.pay_amount, p.amount)

        // Tapping a row opens the app (template set by BudgetWidget).
        views.setOnClickFillInIntent(R.id.pay_row, Intent())
        return views
    }

    private fun daysUntil(isoDate: String): Int? = try {
        val due = SimpleDateFormat("yyyy-MM-dd", Locale.US).parse(isoDate) ?: null
        if (due == null) null else {
            val today = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
            }.timeInMillis
            Math.round((due.time - today).toDouble() / TimeUnit.DAYS.toMillis(1)).toInt()
        }
    } catch (e: Exception) {
        null
    }
}
