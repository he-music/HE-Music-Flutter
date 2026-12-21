package com.ryanheise.just_audio;

import android.media.MediaDataSource;
import java.io.IOException;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.Map;

// Keep the extractor seekable while retaining a cancellation handle for network I/O.
final class MixRangeSource extends MediaDataSource {
    private final URL url;
    private final Map<String, String> headers;
    private final byte[] page = new byte[256 * 1024];
    // Cap extractor scans on unindexed streams at 16 MiB per edge.
    private int pagesLeft = 64;
    private volatile HttpURLConnection active;
    private volatile boolean closed;
    private long size = -1;
    private long start;
    private int length;

    MixRangeSource(String address, Map<String, String> headers) throws IOException {
        url = new URL(address);
        this.headers = headers;
    }

    @Override
    public long getSize() throws IOException {
        if (size < 0) load(0);
        return size;
    }

    @Override
    public int readAt(long position, byte[] buffer, int offset, int count) throws IOException {
        if (closed || position >= getSize()) return -1;
        if (position < start || position >= start + length) load(position);
        int index = (int) (position - start);
        int n = Math.min(count, length - index);
        System.arraycopy(page, index, buffer, offset, n);
        return n;
    }

    private void load(long position) throws IOException {
        if (pagesLeft == 0) throw new IOException("Mix range budget exhausted");
        pagesLeft--;
        HttpURLConnection connection = (HttpURLConnection) url.openConnection();
        connection.setConnectTimeout(10000);
        connection.setReadTimeout(10000);
        for (Map.Entry<String, String> header : headers.entrySet()) {
            connection.setRequestProperty(header.getKey(), header.getValue());
        }
        connection.setRequestProperty("Accept-Encoding", "identity");
        connection.setRequestProperty("Range", "bytes=" + position + "-" + (position + page.length - 1));
        active = connection;
        try {
            if (closed || connection.getResponseCode() != HttpURLConnection.HTTP_PARTIAL) {
                throw new IOException("Byte ranges unavailable");
            }
            String range = connection.getHeaderField("Content-Range");
            if (range == null || !range.startsWith("bytes " + position + "-")) {
                throw new IOException("Invalid media range");
            }
            size = Long.parseLong(range.substring(range.lastIndexOf('/') + 1));
            start = position;
            length = 0;
            try (InputStream stream = connection.getInputStream()) {
                while (length < page.length && !closed) {
                    int n = stream.read(page, length, page.length - length);
                    if (n < 0) break;
                    length += n;
                }
            }
            if (length == 0 || closed) throw new IOException("Incomplete media range");
        } finally {
            active = null;
            connection.disconnect();
        }
    }

    @Override
    public void close() {
        closed = true;
        HttpURLConnection connection = active;
        if (connection != null) connection.disconnect();
    }
}
