package app.studylibrary.study_library

/** Local illumination thresholding; no Android objects or image library. */
internal object DocumentInk {
    fun binary(pixels: IntArray, width: Int, height: Int): ByteArray {
        require(width > 0 && height > 0 && width.toLong() * height == pixels.size.toLong())
        val gray = ByteArray(pixels.size)
        for (i in pixels.indices) {
            val c = pixels[i]
            val alpha = c ushr 24
            val luminance = ((c shr 16 and 255) * 77 + (c shr 8 and 255) * 150 + (c and 255) * 29) ushr 8
            gray[i] = ((luminance * alpha + 255 * (255 - alpha)) / 255).toByte()
        }
        val radius = (minOf(width, height) / 28).coerceIn(1, 96)
        val columns = IntArray(width)
        for (y in 0..minOf(radius, height - 1)) {
            for (x in 0 until width) columns[x] += gray[y * width + x].toInt() and 255
        }
        val stride = (width + 7) / 8
        val result = ByteArray(stride * height) { 255.toByte() }
        for (y in 0 until height) {
            if (y > 0) {
                val leaving = y - radius - 1
                val entering = y + radius
                for (x in 0 until width) {
                    if (leaving >= 0) columns[x] -= gray[leaving * width + x].toInt() and 255
                    if (entering < height) columns[x] += gray[entering * width + x].toInt() and 255
                }
            }
            val rows = minOf(height - 1, y + radius) - maxOf(0, y - radius) + 1
            var sum = 0
            for (x in 0..minOf(radius, width - 1)) sum += columns[x]
            for (x in 0 until width) {
                if (x > 0) {
                    if (x - radius - 1 >= 0) sum -= columns[x - radius - 1]
                    if (x + radius < width) sum += columns[x + radius]
                }
                val count = rows * (minOf(width - 1, x + radius) - maxOf(0, x - radius) + 1)
                val value = gray[y * width + x].toInt() and 255
                // Local mean minus a small contrast margin removes smooth
                // paper shading. Exact black remains black in solid ink areas.
                if (value == 0 || value * count < sum - 10 * count) {
                    val index = y * stride + x / 8
                    result[index] = (result[index].toInt() and (1 shl (7 - x % 8)).inv()).toByte()
                }
            }
        }
        return result
    }
}
