-- 01_create_database.sql
-- Creates the EventDiscovery database. Safe to run again: it does nothing if the database exists.

USE master;
GO

IF DB_ID('EventDiscovery') IS NULL
    CREATE DATABASE EventDiscovery;
GO
