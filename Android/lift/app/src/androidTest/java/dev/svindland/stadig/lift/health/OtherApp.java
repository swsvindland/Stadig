package dev.svindland.stadig.lift.health;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.database.Cursor;
import android.health.connect.HealthConnectException;
import android.health.connect.HealthConnectManager;
import android.health.connect.InsertRecordsResponse;
import android.health.connect.RecordIdFilter;
import android.health.connect.datatypes.ExerciseSessionRecord;
import android.health.connect.datatypes.ExerciseSessionType;
import android.health.connect.datatypes.Metadata;
import android.net.Uri;
import android.os.Bundle;
import android.os.OutcomeReceiver;
import androidx.annotation.RequiresApi;
import java.time.Instant;
import java.util.List;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.TimeUnit;

/**
 * Another app with a workout in Health Connect: the tests' own package, which runs this in a process of its own when the shell asks it to
 * ({@code content call}). It's in Java because that process has nothing of Kotlin's: the tests' app leaves out what's in the one it tests.
 */
@RequiresApi(34)
public final class OtherApp extends ContentProvider {
    @Override
    public boolean onCreate() {
        return true;
    }

    /** "save" with a run's times in milliseconds as "from-to", or "delete". One id, so there's one of them at most. */
    @Override
    public Bundle call(String method, String times, Bundle extras) {
        HealthConnectManager health = getContext().getSystemService(HealthConnectManager.class);
        CompletableFuture<Boolean> done = new CompletableFuture<>();
        if (method.equals("save")) {
            String[] fromTo = times.split("-");
            ExerciseSessionRecord run =
                    new ExerciseSessionRecord.Builder(
                                    new Metadata.Builder().setClientRecordId(ID).build(),
                                    Instant.ofEpochMilli(Long.parseLong(fromTo[0])),
                                    Instant.ofEpochMilli(Long.parseLong(fromTo[1])),
                                    ExerciseSessionType.EXERCISE_SESSION_TYPE_RUNNING)
                            .build();
            health.insertRecords(List.of(run), Runnable::run, new Answer<InsertRecordsResponse>(done));
        } else {
            RecordIdFilter mine = RecordIdFilter.fromClientRecordId(ExerciseSessionRecord.class, ID);
            health.deleteRecords(List.of(mine), Runnable::run, new Answer<Void>(done));
        }
        Bundle said = new Bundle();
        try {
            said.putString("said", done.get(20, TimeUnit.SECONDS) ? "done" : "refused");
        } catch (Exception e) {
            said.putString("said", e.getClass().getSimpleName());
        }
        return said;
    }

    private static final class Answer<T> implements OutcomeReceiver<T, HealthConnectException> {
        private final CompletableFuture<Boolean> done;

        Answer(CompletableFuture<Boolean> done) {
            this.done = done;
        }

        @Override
        public void onResult(T result) {
            done.complete(true);
        }

        @Override
        public void onError(HealthConnectException error) {
            done.complete(false);
        }
    }

    private static final String ID = "stadig-lift-test-run";

    @Override
    public Cursor query(Uri uri, String[] projection, String selection, String[] arguments, String order) {
        return null;
    }

    @Override
    public String getType(Uri uri) {
        return null;
    }

    @Override
    public Uri insert(Uri uri, ContentValues values) {
        return null;
    }

    @Override
    public int delete(Uri uri, String selection, String[] arguments) {
        return 0;
    }

    @Override
    public int update(Uri uri, ContentValues values, String selection, String[] arguments) {
        return 0;
    }
}
