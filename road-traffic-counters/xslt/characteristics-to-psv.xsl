<?xml version="1.0" encoding="UTF-8"?>
<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output method="text" encoding="UTF-8"/>
  <xsl:strip-space elements="*"/>

  <xsl:template match="/">
    <xsl:text>site_id|measurement_index|period_seconds|measurement_type|vehicle_type&#10;</xsl:text>
    <xsl:for-each select="//*[local-name()='measurementSiteRecord']">
      <xsl:variable name="site-id" select="@id"/>
      <xsl:for-each select="./*[local-name()='measurementSpecificCharacteristics']">
        <xsl:value-of select="$site-id"/><xsl:text>|</xsl:text>
        <xsl:value-of select="@index"/><xsl:text>|</xsl:text>
        <xsl:value-of select="(.//*[local-name()='period'])[1]"/><xsl:text>|</xsl:text>
        <xsl:value-of select="(.//*[local-name()='specificMeasurementValueType'])[1]"/><xsl:text>|</xsl:text>
        <xsl:value-of select="(.//*[local-name()='vehicleType'])[1]"/><xsl:text>&#10;</xsl:text>
      </xsl:for-each>
    </xsl:for-each>
  </xsl:template>
</xsl:stylesheet>
