BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261202142246_AddChallengeOf'
)
BEGIN
    ALTER TABLE [BenchmarkRuns] ADD [ChallengeOf] int NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261202142246_AddChallengeOf'
)
BEGIN
    CREATE INDEX [IX_BenchmarkRuns_ChallengeOf] ON [BenchmarkRuns] ([ChallengeOf]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261202142246_AddChallengeOf'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261202142246_AddChallengeOf', N'10.0.10');
END;

COMMIT;
GO

