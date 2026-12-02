using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace ThermoHammer.Api.Migrations
{
    /// <inheritdoc />
    public partial class AddChallengeOf : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<int>(
                name: "ChallengeOf",
                table: "BenchmarkRuns",
                type: "int",
                nullable: true);

            migrationBuilder.CreateIndex(
                name: "IX_BenchmarkRuns_ChallengeOf",
                table: "BenchmarkRuns",
                column: "ChallengeOf");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "IX_BenchmarkRuns_ChallengeOf",
                table: "BenchmarkRuns");

            migrationBuilder.DropColumn(
                name: "ChallengeOf",
                table: "BenchmarkRuns");
        }
    }
}
