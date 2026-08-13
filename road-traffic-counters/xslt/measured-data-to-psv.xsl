<?xml version="1.0" encoding="UTF-8"?>
<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output method="text" encoding="UTF-8"/>
  <xsl:strip-space elements="*"/>

  <xsl:template match="/">
    <xsl:text>site_id|measurement_time|measurement_index|vehicle_flow_rate|average_speed_kmh|input_values|data_error&#10;</xsl:text>
    <xsl:for-each select="//*[local-name()='siteMeasurements']">
      <xsl:variable name="site-id" select="(.//*[local-name()='measurementSiteReference'])[1]/@id"/>
      <xsl:variable name="measurement-time" select="(.//*[local-name()='measurementTimeDefault'])[1]"/>
      <xsl:for-each select="./*[local-name()='measuredValue']">
        <xsl:value-of select="$site-id"/><xsl:text>|</xsl:text>
        <xsl:value-of select="$measurement-time"/><xsl:text>|</xsl:text>
        <xsl:value-of select="@index"/><xsl:text>|</xsl:text>
        <xsl:value-of select="(.//*[local-name()='vehicleFlowRate'])[1]"/><xsl:text>|</xsl:text>
        <xsl:value-of select="(.//*[local-name()='speed'])[1]"/><xsl:text>|</xsl:text>
        <xsl:value-of select="(.//*[local-name()='averageVehicleSpeed'])[1]/@numberOfInputValuesUsed"/><xsl:text>|</xsl:text>
        <xsl:value-of select="(.//*[local-name()='dataError'])[1]"/><xsl:text>&#10;</xsl:text>
      </xsl:for-each>
    </xsl:for-each>
  </xsl:template>
</xsl:stylesheet>
