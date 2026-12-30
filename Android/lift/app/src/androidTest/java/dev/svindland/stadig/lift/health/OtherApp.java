package dev.svindland.stadig.lift.health;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.database.Cursor;
import android.health.connect.AggregateRecordsRequest;
import android.health.connect.AggregateRecordsResponse;
import android.health.connect.HealthConnectException;
import android.health.connect.HealthConnectManager;
import android.health.connect.InsertRecordsResponse;
import android.health.connect.ReadRecordsRequestUsingFilters;
import android.health.connect.ReadRecordsResponse;
import android.health.connect.RecordIdFilter;
import android.health.connect.TimeInstantRangeFilter;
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
import java.util.function.Consumer;
import java.util.function.Function;

/**
 * Another app with a workout in Health Connect, and what it gets of the others': the tests' own package, which runs this in a process of its
 * own when the shell asks it to ({@code content call}). That alone doesn't put it on screen, and {@link OtherScreen} does. It's in Java
 * because that process has nothing of Kotlin's: the tests' app leaves out what's in the one it tests.
 */
@RequiresApi(34)
public final class OtherApp extends ContentProvider {
    @Override
    public boolean onCreate() {
        return true;
    }

    /**
     * "save" with a run's times in milliseconds as "from-to", or "delete". One id, so there's one of them at most. "read" says whose workouts of
     * the last two hours it gets, and "total" whether it gets the time they come to. No value is said.
     */
    @Override
    public Bundle call(String method, String times, Bundle extras) {
        HealthConnectManager health = getContext().getSystemService(HealthConnectManager.class);
        Bundle said = new Bundle();
        said.putString(
                "said",
                switch (method) {
                    case "save" -> save(health, times.split("-"));
                    case "delete" -> delete(health);
                    case "read" -> read(health);
                    case "total" -> total(health);
                    default -> "nothing";
                });
        return said;
    }

    private static String save(HealthConnectManager health, String[] fromTo) {
        ExerciseSessionRecord run =
                new ExerciseSessionRecord.Builder(
                                new Metadata.Builder().setClientRecordId(ID).build(),
                                Instant.ofEpochMilli(Long.parseLong(fromTo[0])),
                                Instant.ofEpochMilli(Long.parseLong(fromTo[1])),
                                ExerciseSessionType.EXERCISE_SESSION_TYPE_RUNNING)
                        .build();
        return OtherApp.<InsertRecordsResponse>asks(
                answer -> health.insertRecords(List.of(run), Runnable::run, answer), saved -> "done");
    }

    private static String delete(HealthConnectManager health) {
        RecordIdFilter mine = RecordIdFilter.fromClientRecordId(ExerciseSessionRecord.class, ID);
        return OtherApp.<Void>asks(answer -> health.deleteRecords(List.of(mine), Runnable::run, answer), gone -> "done");
    }

    private String read(HealthConnectManager health) {
        ReadRecordsRequestUsingFilters<ExerciseSessionRecord> lately =
                new ReadRecordsRequestUsingFilters.Builder<>(ExerciseSessionRecord.class)
                        .setTimeRangeFilter(twoHours())
                        .build();
        return OtherApp.<ReadRecordsResponse<ExerciseSessionRecord>>asks(
                answer -> health.readRecords(lately, Runnable::run, answer),
                found -> {
                    boolean own = false;
                    boolean others = false;
                    for (ExerciseSessionRecord workout : found.getRecords()) {
                        String app = workout.getMetadata().getDataOrigin().getPackageName();
                        if (getContext().getPackageName().equals(app)) own = true;
                        else others = true;
                    }
                    return own && others ? "own and others" : own ? "own" : others ? "others" : "nobody";
                });
    }

    private static String total(HealthConnectManager health) {
        AggregateRecordsRequest<Long> lately =
                new AggregateRecordsRequest.Builder<Long>(twoHours())
                        .addAggregationType(ExerciseSessionRecord.EXERCISE_DURATION_TOTAL)
                        .build();
        return OtherApp.<AggregateRecordsResponse<Long>>asks(
                answer -> health.aggregate(lately, Runnable::run, answer),
                came -> came.get(ExerciseSessionRecord.EXERCISE_DURATION_TOTAL) == null ? "none" : "some");
    }

    private static TimeInstantRangeFilter twoHours() {
        Instant now = Instant.now();
        return new TimeInstantRangeFilter.Builder().setStartTime(now.minusSeconds(7_200)).setEndTime(now).build();
    }

    /** What {@code words} says of the answer, or the error's number. */
    private static <T> String asks(
            Consumer<OutcomeReceiver<T, HealthConnectException>> question, Function<T, String> words) {
        CompletableFuture<String> said = new CompletableFuture<>();
        question.accept(
                new OutcomeReceiver<T, HealthConnectException>() {
                    @Override
                    public void onResult(T result) {
                        said.complete(words.apply(result));
                    }

                    @Override
                    public void onError(HealthConnectException error) {
                        said.complete("error " + error.getErrorCode());
                    }
                });
        try {
            return said.get(20, TimeUnit.SECONDS);
        } catch (Exception e) {
            return e.getClass().getSimpleName();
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
