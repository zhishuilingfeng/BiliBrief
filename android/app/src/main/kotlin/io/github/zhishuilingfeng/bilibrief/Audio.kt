package io.github.zhishuilingfeng.bilibrief

import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import java.io.File
import java.io.FileOutputStream

internal object Audio {
    // Output is signed 16-bit little-endian PCM. Dart handles downmixing.
    fun decode(input: String, output: String, stop: String): Int {
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(input)
            val index = (0 until extractor.trackCount).first {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
            }
            extractor.selectTrack(index)
            val format = extractor.getTrackFormat(index)
            val codec = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
            try {
                codec.configure(format, null, null, 0)
                codec.start()
                val info = MediaCodec.BufferInfo()
                val flag = File(stop)
                var sentEnd = false
                var outputFormat = 0
                var total = 0L
                var idle = 0
                FileOutputStream(output).use { out ->
                    while (!flag.exists()) {
                        if (!sentEnd) {
                            val n = codec.dequeueInputBuffer(10000L)
                            if (n >= 0) {
                                val data = codec.getInputBuffer(n)!!
                                data.clear()
                                val size = extractor.readSampleData(data, 0)
                                if (size < 0) {
                                    codec.queueInputBuffer(n, 0, 0, 0L, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                                    sentEnd = true
                                } else {
                                    codec.queueInputBuffer(n, 0, size, extractor.sampleTime, 0)
                                    extractor.advance()
                                }
                            }
                        }
                        val n = codec.dequeueOutputBuffer(info, 10000L)
                        if (n == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                            val f = codec.outputFormat
                            if (f.containsKey(MediaFormat.KEY_PCM_ENCODING)) {
                                require(f.getInteger(MediaFormat.KEY_PCM_ENCODING) == AudioFormat.ENCODING_PCM_16BIT)
                            }
                            val rate = f.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                            val channels = f.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                            require(rate in 8000..192000 && channels in 1..8)
                            require(outputFormat == 0 || outputFormat == rate * 16 + channels)
                            outputFormat = rate * 16 + channels
                        } else if (n >= 0) {
                            idle = 0
                            if (info.size > 0) {
                                val data = codec.getOutputBuffer(n)!!
                                data.position(info.offset)
                                data.limit(info.offset + info.size)
                                while (data.hasRemaining()) out.channel.write(data)
                                total += info.size
                                require(total <= 6L * 3600 * (outputFormat / 16) * (outputFormat % 16) * 2)
                            }
                            codec.releaseOutputBuffer(n, false)
                            if ((info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) break
                        } else {
                            require(++idle < 3000)
                        }
                    }
                }
                return if (total > 0L) outputFormat else 0
            } finally {
                codec.release()
            }
        } finally {
            extractor.release()
        }
    }
}
