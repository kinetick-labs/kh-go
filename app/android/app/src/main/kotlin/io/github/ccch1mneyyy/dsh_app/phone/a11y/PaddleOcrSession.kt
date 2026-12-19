package io.github.ccch1mneyyy.dsh_app.phone.a11y

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import ai.onnxruntime.TensorInfo
import android.content.Context
import android.graphics.Bitmap
import java.nio.FloatBuffer
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * On-device PP-OCRv4 recognizer. The models and dictionary are assets; there is
 * no SDK, no network client and no install identifier in this path.
 *
 * The detector is a DB text map. [boxes] turns its thresholded pixels into
 * axis-aligned text lines. That loses the slight rotation a deskewing polygon
 * would keep, but phone screenshots are upright; the recognizer receives the
 * same line pixels and returns its own confidence for each line.
 */
internal class PaddleOcrSession private constructor(
    private val options: OrtSession.SessionOptions,
    private val det: OrtSession,
    private val rec: OrtSession,
    private val keys: List<String>,
) {
    private val worker: ExecutorService = Executors.newSingleThreadExecutor { work ->
        Thread(work, "kh-local-ocr").apply { isDaemon = true }
    }
    @Volatile private var closed = false

    fun start(
        bitmap: Bitmap,
        beforeProcess: () -> Boolean,
        accepting: () -> Boolean,
        complete: (LocalOcrResult) -> Unit,
    ): Boolean {
        if (!beforeProcess()) return false
        try {
            worker.execute {
                val result = try {
                    if (!accepting() || closed) {
                        LocalOcrResult.Unavailable(LocalOcrResult.Reason.CANCELLED)
                    } else {
                        recognize(bitmap, accepting)
                    }
                } catch (_: Exception) {
                    LocalOcrResult.Failed(LocalOcrResult.Failure.ENGINE)
                }
                complete(
                    if (!accepting() || closed) {
                        LocalOcrResult.Unavailable(LocalOcrResult.Reason.CANCELLED)
                    } else {
                        result
                    },
                )
            }
        } catch (_: RejectedExecutionException) {
            return false
        }
        return true
    }

    fun close() {
        closed = true
        worker.shutdown()
        try {
            det.close()
        } catch (_: Exception) {
        }
        try {
            rec.close()
        } catch (_: Exception) {
        }
        try {
            options.close()
        } catch (_: Exception) {
        }
    }

    private fun recognize(bitmap: Bitmap, accepting: () -> Boolean): LocalOcrResult {
        val input = detectorInput(bitmap)
        val probabilities = runDetector(input)
        val boxes = boxes(probabilities, input.mapWidth, input.mapHeight,
            input.sourceWidth, input.sourceHeight,
            input.sourceWidth.toFloat() / input.mapWidth,
            input.sourceHeight.toFloat() / input.mapHeight)
        val lines = ArrayList<LocalOcrResult.Line>()
        var bytes = 0
        for (box in boxes) {
            if (!accepting() || closed) return LocalOcrResult.Unavailable(LocalOcrResult.Reason.CANCELLED)
            val (text, confidence) = recognizeLine(bitmap, box)
            if (text.isBlank()) continue
            val size = text.toByteArray(Charsets.UTF_8).size
            if (text.length > MAX_TEXT_BYTES || bytes + size > MAX_TEXT_BYTES) {
                return LocalOcrResult.Failed(LocalOcrResult.Failure.RESULT_LIMIT)
            }
            bytes += size
            lines.add(LocalOcrResult.Line(
                text = text,
                left = box.left,
                top = box.top,
                right = box.right,
                bottom = box.bottom,
                confidence = confidence,
            ))
            if (lines.size > MAX_LINES) return LocalOcrResult.Failed(LocalOcrResult.Failure.RESULT_LIMIT)
        }
        if (!accepting() || closed) return LocalOcrResult.Unavailable(LocalOcrResult.Reason.CANCELLED)
        return LocalOcrResult.Recognized(lines)
    }

    private data class DetectorInput(
        val values: FloatArray,
        val mapWidth: Int,
        val mapHeight: Int,
        val sourceWidth: Int,
        val sourceHeight: Int,
    )

    private fun detectorInput(bitmap: Bitmap): DetectorInput {
        val sourceWidth = bitmap.width
        val sourceHeight = bitmap.height
        if (sourceWidth <= 0 || sourceHeight <= 0) throw IllegalArgumentException("empty bitmap")
        val ratio = min(1f, MAX_DETECTOR_SIDE / max(sourceWidth, sourceHeight).toFloat())
        var width = (sourceWidth * ratio).roundToInt().coerceAtLeast(32)
        var height = (sourceHeight * ratio).roundToInt().coerceAtLeast(32)
        width = ((width + 16) / 32) * 32
        height = ((height + 16) / 32) * 32
        width = width.coerceAtMost(MAX_DETECTOR_SIDE)
        height = height.coerceAtMost(MAX_DETECTOR_SIDE)
        val scaled = Bitmap.createScaledBitmap(bitmap, width, height, true)
        val pixels = IntArray(width * height)
        scaled.getPixels(pixels, 0, width, 0, 0, width, height)
        if (scaled !== bitmap) scaled.recycle()
        val plane = width * height
        val values = FloatArray(plane * 3)
        for (i in pixels.indices) {
            val pixel = pixels[i]
            values[i] = (((pixel shr 16) and 0xff) / 255f - DET_MEAN[0]) / DET_STD[0]
            values[plane + i] = (((pixel shr 8) and 0xff) / 255f - DET_MEAN[1]) / DET_STD[1]
            values[plane * 2 + i] = ((pixel and 0xff) / 255f - DET_MEAN[2]) / DET_STD[2]
        }
        return DetectorInput(values, width, height, sourceWidth, sourceHeight)
    }

    private fun runDetector(input: DetectorInput): FloatArray {
        val tensor = OnnxTensor.createTensor(
            OrtEnvironment.getEnvironment(),
            FloatBuffer.wrap(input.values),
            longArrayOf(1, 3, input.mapHeight.toLong(), input.mapWidth.toLong()),
        )
        tensor.use {
            det.run(mapOf(det.inputNames.first() to tensor)).use { result ->
                val output = result.get(0) as OnnxTensor
                val shape = (output.info as TensorInfo).shape
                if (shape.size != 4) throw IllegalStateException("unexpected detector output")
                val height = shape[2].toInt()
                val width = shape[3].toInt()
                val buffer = output.floatBuffer
                val values = FloatArray(width * height)
                buffer.get(values)
                return values
            }
        }
    }

    private data class Box(val left: Int, val top: Int, val right: Int, val bottom: Int)

    private fun boxes(
        probabilities: FloatArray,
        width: Int,
        height: Int,
        sourceWidth: Int,
        sourceHeight: Int,
        scaleX: Float,
        scaleY: Float,
    ): List<Box> {
        val size = width * height
        if (probabilities.size < size) throw IllegalStateException("short detector output")
        val mask = BooleanArray(size)
        for (i in 0 until size) mask[i] = probabilities[i] > DET_BOX_THRESHOLD
        val seen = BooleanArray(size)
        val queue = IntArray(size)
        val boxes = ArrayList<Box>()
        for (start in 0 until size) {
            if (!mask[start] || seen[start]) continue
            var head = 0
            var tail = 0
            queue[tail++] = start
            seen[start] = true
            var minX = start % width
            var maxX = minX
            var minY = start / width
            var maxY = minY
            var count = 0
            var score = 0f
            while (head < tail) {
                val index = queue[head++]
                val x = index % width
                val y = index / width
                count++
                score += probabilities[index]
                if (x < minX) minX = x
                if (x > maxX) maxX = x
                if (y < minY) minY = y
                if (y > maxY) maxY = y
                val fromX = max(0, x - 1)
                val toX = min(width - 1, x + 1)
                val fromY = max(0, y - 1)
                val toY = min(height - 1, y + 1)
                for (ny in fromY..toY) {
                    for (nx in fromX..toX) {
                        val neighbour = ny * width + nx
                        if (mask[neighbour] && !seen[neighbour]) {
                            seen[neighbour] = true
                            queue[tail++] = neighbour
                        }
                    }
                }
            }
            val boxWidth = maxX - minX + 1
            val boxHeight = maxY - minY + 1
            if (boxWidth < MIN_BOX_SIDE || boxHeight < MIN_BOX_SIDE) continue
            if (score / count < DET_SCORE_THRESHOLD) continue
            val padX = max(2, (boxWidth * 0.02f).roundToInt())
            val padY = max(3, (boxHeight * 0.35f).roundToInt())
            val left = ((minX - padX) * scaleX).roundToInt().coerceIn(0, sourceWidth - 1)
            val top = ((minY - padY) * scaleY).roundToInt().coerceIn(0, sourceHeight - 1)
            val right = ((maxX + padX) * scaleX).roundToInt().coerceIn(left + 1, sourceWidth)
            val bottom = ((maxY + padY) * scaleY).roundToInt().coerceIn(top + 1, sourceHeight)
            if (right - left < MIN_BOX_SIDE || bottom - top < MIN_BOX_SIDE) continue
            boxes.add(Box(left, top, right, bottom))
        }
        boxes.sortWith(compareBy({ (it.top + it.bottom) / 2 }, { it.left }))
        return boxes
    }

    private fun recognizeLine(bitmap: Bitmap, box: Box): Pair<String, Float> {
        val width = box.right - box.left
        val height = box.bottom - box.top
        val crop = Bitmap.createBitmap(bitmap, box.left, box.top, width, height)
        val scaledWidth = max(1, (width * REC_HEIGHT / height.toFloat()).roundToInt())
        val scaled = Bitmap.createScaledBitmap(crop, scaledWidth, REC_HEIGHT, true)
        if (scaled !== crop) crop.recycle()
        val pixels = IntArray(scaledWidth * REC_HEIGHT)
        scaled.getPixels(pixels, 0, scaledWidth, 0, 0, scaledWidth, REC_HEIGHT)
        if (scaled !== bitmap) scaled.recycle()
        val plane = scaledWidth * REC_HEIGHT
        val values = FloatArray(plane * 3)
        for (i in pixels.indices) {
            val pixel = pixels[i]
            values[i] = (((pixel shr 16) and 0xff) / 255f - 0.5f) / 0.5f
            values[plane + i] = (((pixel shr 8) and 0xff) / 255f - 0.5f) / 0.5f
            values[plane * 2 + i] = ((pixel and 0xff) / 255f - 0.5f) / 0.5f
        }
        val tensor = OnnxTensor.createTensor(
            OrtEnvironment.getEnvironment(),
            FloatBuffer.wrap(values),
            longArrayOf(1, 3, REC_HEIGHT.toLong(), scaledWidth.toLong()),
        )
        tensor.use {
            rec.run(mapOf(rec.inputNames.first() to tensor)).use { result ->
                val output = result.get(0) as OnnxTensor
                val shape = (output.info as TensorInfo).shape
                if (shape.size != 3) throw IllegalStateException("unexpected recognizer output")
                val steps = shape[1].toInt()
                val classes = shape[2].toInt()
                val buffer = output.floatBuffer
                val data = FloatArray(steps * classes)
                buffer.get(data)
                return decodeCtc(data, steps, classes, keys)
            }
        }
    }

    companion object {
        private const val MAX_DETECTOR_SIDE = 960
        private const val REC_HEIGHT = 48
        private const val MAX_LINES = 256
        private const val MAX_TEXT_BYTES = 16 * 1024
        private const val DET_BOX_THRESHOLD = 0.3f
        private const val DET_SCORE_THRESHOLD = 0.55f
        private const val MIN_BOX_SIDE = 3
        private val DET_MEAN = floatArrayOf(0.485f, 0.456f, 0.406f)
        private val DET_STD = floatArrayOf(0.229f, 0.224f, 0.225f)

        fun create(context: Context): PaddleOcrSession {
            val environment = OrtEnvironment.getEnvironment()
            val options = OrtSession.SessionOptions()
            options.setIntraOpNumThreads(2)
            options.setInterOpNumThreads(1)
            val det = environment.createSession(asset(context, "ocr/ch_PP-OCRv4_det_mobile.onnx"), options)
            val rec = environment.createSession(asset(context, "ocr/ch_PP-OCRv4_rec_mobile.onnx"), options)
            val keys = context.assets.open("ocr/ppocr_keys_v1.txt").bufferedReader(Charsets.UTF_8).use { reader ->
                buildList {
                    add("#")
                    addAll(reader.readLines())
                    add(" ")
                }
            }
            return PaddleOcrSession(options, det, rec, keys)
        }

        private fun asset(context: Context, name: String): ByteArray =
            context.assets.open(name).use { it.readBytes() }

        /**
         * CTC greedy decoding. Class 0 is the blank; repeats of a class are
         * emitted once, exactly like RapidOCR's PP-OCR post-processing.
         */
        internal fun decodeCtc(data: FloatArray, steps: Int, classes: Int, keys: List<String>): Pair<String, Float> {
            val text = StringBuilder()
            var score = 0f
            var count = 0
            var previous = 0
            for (step in 0 until steps) {
                val offset = step * classes
                var best = 0
                var bestScore = data[offset]
                for (c in 1 until classes) {
                    val value = data[offset + c]
                    if (value > bestScore) {
                        best = c
                        bestScore = value
                    }
                }
                if (best != 0 && best != previous && best < keys.size) {
                    text.append(keys[best])
                    score += bestScore
                    count++
                }
                previous = best
            }
            return text.toString() to if (count == 0) 0f else score / count
        }
    }
}
