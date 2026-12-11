using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace ThermoHammer.Api.Migrations
{
    /// <inheritdoc />
    public partial class AddDeviceSpecs : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<int>(
                name: "Specs_CpuBaseMhz",
                table: "Hammers",
                type: "int",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "Specs_CpuCores",
                table: "Hammers",
                type: "int",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "Specs_CpuLayout",
                table: "Hammers",
                type: "nvarchar(16)",
                maxLength: 16,
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "Specs_CpuMaxMhz",
                table: "Hammers",
                type: "int",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "Specs_CpuThreads",
                table: "Hammers",
                type: "int",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "Specs_RamGb",
                table: "Hammers",
                type: "int",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "Specs_RamModules",
                table: "Hammers",
                type: "int",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "Specs_RamSpeedMts",
                table: "Hammers",
                type: "int",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "Specs_RamType",
                table: "Hammers",
                type: "nvarchar(12)",
                maxLength: 12,
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "Specs_CpuBaseMhz",
                table: "BenchmarkRuns",
                type: "int",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "Specs_CpuCores",
                table: "BenchmarkRuns",
                type: "int",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "Specs_CpuLayout",
                table: "BenchmarkRuns",
                type: "nvarchar(16)",
                maxLength: 16,
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "Specs_CpuMaxMhz",
                table: "BenchmarkRuns",
                type: "int",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "Specs_CpuThreads",
                table: "BenchmarkRuns",
                type: "int",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "Specs_RamGb",
                table: "BenchmarkRuns",
                type: "int",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "Specs_RamModules",
                table: "BenchmarkRuns",
                type: "int",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "Specs_RamSpeedMts",
                table: "BenchmarkRuns",
                type: "int",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "Specs_RamType",
                table: "BenchmarkRuns",
                type: "nvarchar(12)",
                maxLength: 12,
                nullable: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "Specs_CpuBaseMhz",
                table: "Hammers");

            migrationBuilder.DropColumn(
                name: "Specs_CpuCores",
                table: "Hammers");

            migrationBuilder.DropColumn(
                name: "Specs_CpuLayout",
                table: "Hammers");

            migrationBuilder.DropColumn(
                name: "Specs_CpuMaxMhz",
                table: "Hammers");

            migrationBuilder.DropColumn(
                name: "Specs_CpuThreads",
                table: "Hammers");

            migrationBuilder.DropColumn(
                name: "Specs_RamGb",
                table: "Hammers");

            migrationBuilder.DropColumn(
                name: "Specs_RamModules",
                table: "Hammers");

            migrationBuilder.DropColumn(
                name: "Specs_RamSpeedMts",
                table: "Hammers");

            migrationBuilder.DropColumn(
                name: "Specs_RamType",
                table: "Hammers");

            migrationBuilder.DropColumn(
                name: "Specs_CpuBaseMhz",
                table: "BenchmarkRuns");

            migrationBuilder.DropColumn(
                name: "Specs_CpuCores",
                table: "BenchmarkRuns");

            migrationBuilder.DropColumn(
                name: "Specs_CpuLayout",
                table: "BenchmarkRuns");

            migrationBuilder.DropColumn(
                name: "Specs_CpuMaxMhz",
                table: "BenchmarkRuns");

            migrationBuilder.DropColumn(
                name: "Specs_CpuThreads",
                table: "BenchmarkRuns");

            migrationBuilder.DropColumn(
                name: "Specs_RamGb",
                table: "BenchmarkRuns");

            migrationBuilder.DropColumn(
                name: "Specs_RamModules",
                table: "BenchmarkRuns");

            migrationBuilder.DropColumn(
                name: "Specs_RamSpeedMts",
                table: "BenchmarkRuns");

            migrationBuilder.DropColumn(
                name: "Specs_RamType",
                table: "BenchmarkRuns");
        }
    }
}
