package com.rohanbabbar.pagesnap

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.io.File

/**
 * Draws the home-screen widget from the strings the Flutter app saved
 * (see lib/services/home_widget_service.dart; keys must match).
 *
 * The widget can't run Flutter code: the launcher draws these native views
 * itself, so all the logic (which book, left-off text) happens in Dart and
 * this class only fills in the views.
 */
class PageSnapWidgetProvider : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.pagesnap_widget)
            val bookId = widgetData.getString("book_id", "").orEmpty()

            if (bookId.isEmpty()) {
                showEmpty(context, views)
            } else {
                showBook(views, widgetData, bookId)
            }

            // Tap → open the app on this book (Flutter reads the URI).
            val uri = Uri.parse(if (bookId.isEmpty()) "pagesnap://home" else "pagesnap://book?id=$bookId")
            views.setOnClickPendingIntent(
                R.id.widget_root,
                HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, uri),
            )
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    private fun showEmpty(context: Context, views: RemoteViews) {
        views.setTextViewText(R.id.title, context.getString(R.string.widget_empty_title))
        views.setTextViewText(R.id.pages, context.getString(R.string.widget_empty_text))
        views.setTextViewText(R.id.cover_placeholder, "")
        views.setViewVisibility(R.id.cover_placeholder, View.VISIBLE)
        views.setViewVisibility(R.id.cover, View.GONE)
        views.setViewVisibility(R.id.progress, View.GONE)
        views.setViewVisibility(R.id.left_off, View.GONE)
        views.setViewVisibility(R.id.note, View.GONE)
    }

    private fun showBook(views: RemoteViews, data: SharedPreferences, bookId: String) {
        val title = data.getString("title", "").orEmpty()
        val leftOff = data.getString("left_off", "").orEmpty()
        val note = data.getString("note", "").orEmpty()
        val progress = data.getString("progress", "0")?.toIntOrNull() ?: 0

        views.setTextViewText(R.id.title, title)
        views.setTextViewText(R.id.pages, data.getString("pages", "").orEmpty())
        views.setViewVisibility(R.id.progress, View.VISIBLE)
        views.setProgressBar(R.id.progress, 100, progress, false)

        views.setTextViewText(R.id.left_off, leftOff)
        views.setViewVisibility(R.id.left_off, if (leftOff.isEmpty()) View.GONE else View.VISIBLE)
        views.setTextViewText(R.id.note, if (note.isEmpty()) "" else "Note: $note")
        views.setViewVisibility(R.id.note, if (note.isEmpty()) View.GONE else View.VISIBLE)
        // Leave room for the note line on a 2-row widget.
        views.setInt(R.id.left_off, "setMaxLines", if (note.isEmpty()) 3 else 2)

        val cover = loadCover(data.getString("cover_path", "").orEmpty())
        views.setTextViewText(R.id.cover_placeholder, title)
        if (cover != null) {
            views.setImageViewBitmap(R.id.cover, cover)
            views.setViewVisibility(R.id.cover, View.VISIBLE)
            views.setViewVisibility(R.id.cover_placeholder, View.GONE)
        } else {
            views.setViewVisibility(R.id.cover, View.GONE)
            views.setViewVisibility(R.id.cover_placeholder, View.VISIBLE)
        }
    }

    /**
     * Decodes the cached cover, downsampled. WHY: widget bitmaps are sent to
     * the launcher process and there's a size cap; a full-size cover could
     * make the whole update fail silently.
     */
    private fun loadCover(path: String): Bitmap? {
        if (path.isEmpty() || !File(path).exists()) return null
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        if (bounds.outHeight <= 0) return null
        var sample = 1
        while (bounds.outHeight / (sample * 2) >= MAX_COVER_PX) sample *= 2
        return BitmapFactory.decodeFile(path, BitmapFactory.Options().apply { inSampleSize = sample })
    }

    companion object {
        private const val MAX_COVER_PX = 300
    }
}
