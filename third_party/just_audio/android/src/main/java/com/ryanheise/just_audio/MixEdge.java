package com.ryanheise.just_audio;

import android.content.Context;
import android.media.AudioFormat;
import android.media.MediaCodec;
import android.media.MediaExtractor;
import android.media.MediaFormat;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel.Result;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.util.Arrays;
import java.util.Map;
import java.util.HashMap;
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.FutureTask;
import java.util.concurrent.RejectedExecutionException;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;

// Decode only the requested window. No output surface, audio track or audio focus.
final class MixEdge {
    // A deck pair may be replaced while the old pair is shutting down.
    private final ThreadPoolExecutor workers = new ThreadPoolExecutor(
            2, 2, 20, TimeUnit.SECONDS, new ArrayBlockingQueue<>(2));
    MixEdge() {
        workers.allowCoreThreadTimeOut(true);
    }

    private final Handler main = new Handler(Looper.getMainLooper());
    private final Map<Number, Read> jobs = new HashMap<>();

    private final class Read {
        final Result result;
        final FutureTask<Object> task;
        volatile MixRangeSource remote;

        Read(Context context, MethodCall call, Result result, Number id) {
            this.result = result;
            task = new FutureTask<>(() -> {
                Object edge = readWindow(context, call);
                main.post(() -> {
                    if (jobs.remove(id, this)) result.success(edge);
                });
                return null;
            });
        }

        private Object readWindow(Context context, MethodCall call) {
            try {
                Uri uri = Uri.parse(call.argument("uri"));
                if ("http".equals(uri.getScheme()) || "https".equals(uri.getScheme())) {
                    remote = new MixRangeSource(uri.toString(), call.argument("headers"));
                }
                if (Thread.currentThread().isInterrupted()) return null;
                return decode(context, call, remote);
            } catch (IOException | RuntimeException error) {
                return null;
            } finally {
                if (remote != null) remote.close();
            }
        }
    }

    void read(Context context, MethodCall call, Result result) {
        Number id = call.argument("id");
        Read read = new Read(context, call, result, id);
        jobs.put(id, read);
        try {
            workers.execute(read.task);
        } catch (RejectedExecutionException full) {
            cancel(id);
        }
    }

    void cancel(Number id) {
        Read read = jobs.remove(id);
        if (read == null) return;
        read.task.cancel(true);
        workers.remove(read.task);
        if (read.remote != null) read.remote.close();
        read.result.success(null);
    }

    void cancelAll() {
        for (Number id : jobs.keySet().toArray(new Number[0])) cancel(id);
    }

    private static Object decode(Context context, MethodCall call, MixRangeSource remote) throws IOException {
        MediaExtractor extractor = new MediaExtractor();
        MediaCodec codec = null;
        try {
            String address = call.argument("uri");
            Map<String, String> headers = call.argument("headers");
            long start = ((Number) call.argument("startUs")).longValue();
            long end = ((Number) call.argument("endUs")).longValue();
            if (remote != null) extractor.setDataSource(remote);
            else extractor.setDataSource(context, Uri.parse(address), headers);
            for (int i = 0; i < extractor.getTrackCount(); i++) {
                MediaFormat format = extractor.getTrackFormat(i);
                String mime = format.getString(MediaFormat.KEY_MIME);
                if (mime == null || !mime.startsWith("audio/")) continue;
                extractor.selectTrack(i);
                if (start > 0) extractor.seekTo(start, MediaExtractor.SEEK_TO_PREVIOUS_SYNC);
                codec = MediaCodec.createDecoderByType(mime);
                codec.configure(format, null, null, 0);
                codec.start();
                break;
            }
            if (codec == null) return null;
            boolean eof = false;
            MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
            float[] samples = null;
            int count = 0, rate = 0;
            int phase = 0, frames = 0;
            float sum = 0;
            while (!Thread.currentThread().isInterrupted()) {
                if (!eof) {
                    int slot = codec.dequeueInputBuffer(10000);
                    if (slot >= 0) {
                        long time = extractor.getSampleTime();
                        int size = time < 0 || time >= end ? -1 :
                            extractor.readSampleData(codec.getInputBuffer(slot), 0);
                        eof = size < 0;
                        codec.queueInputBuffer(slot, 0, Math.max(0, size), Math.max(0, time),
                            eof ? MediaCodec.BUFFER_FLAG_END_OF_STREAM : 0);
                        if (!eof) extractor.advance();
                    }
                }
                int output = codec.dequeueOutputBuffer(info, 10000);
                if (output < 0) continue;
                if (info.size > 0) {
                    MediaFormat format = codec.getOutputFormat(output);
                    rate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE);
                    int channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT);
                    int encoding = format.containsKey("pcm-encoding") ?
                        format.getInteger("pcm-encoding") : AudioFormat.ENCODING_PCM_16BIT;
                    if (encoding != AudioFormat.ENCODING_PCM_FLOAT &&
                        encoding != AudioFormat.ENCODING_PCM_16BIT) return null;
                    boolean fp = encoding == AudioFormat.ENCODING_PCM_FLOAT;
                    if (samples == null) samples = new float[(int) ((end - start) * 12000 / 1000000)];
                    ByteBuffer buffer = codec.getOutputBuffer(output).order(ByteOrder.nativeOrder());
                    int stride = channels * (fp ? 4 : 2);
                    int skip = (int) Math.max(0, (start - info.presentationTimeUs) * rate / 1000000);
                    for (int i = skip * stride; i + stride <= info.size && count < samples.length; i += stride) {
                        int offset = info.offset + i;
                        // Integrate source frames across codec buffer boundaries.
                        for (int channel = 0; channel < channels; channel++) {
                            sum += fp ? buffer.getFloat(offset + 4 * channel) :
                                buffer.getShort(offset + 2 * channel) / 32768f;
                        }
                        frames++;
                        phase += 12000;
                        if (phase >= rate) {
                            float mono = sum / (frames * channels);
                            while (phase >= rate && count < samples.length) {
                                samples[count++] = mono;
                                phase -= rate;
                            }
                            frames = 0;
                            sum = 0;
                        }
                    }
                }
                codec.releaseOutputBuffer(output, false);
                if ((info.flags & MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0 ||
                    (samples != null && count == samples.length)) break;
            }
            if (count == 0 || Thread.currentThread().isInterrupted()) return null;
            return Arrays.asList(12000, count == samples.length ? samples : Arrays.copyOf(samples, count));
        } finally {
            extractor.release();
            if (codec != null) codec.release();
        }
    }
}
