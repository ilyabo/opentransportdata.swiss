<?xml version="1.0" encoding="UTF-8"?>
<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output method="text" encoding="UTF-8"/>
  <xsl:strip-space elements="*"/>

  <xsl:template match="/">
    <xsl:text>site_id|site_version|number_of_lanes|carriageway|lane|tmc_direction|tmc_location_code|tmc_table_number|tmc_table_version|latitude|longitude&#10;</xsl:text>
    <xsl:for-each select="//*[local-name()='measurementSiteRecord']">
      <xsl:value-of select="@id"/><xsl:text>|</xsl:text>
      <xsl:value-of select="@version"/><xsl:text>|</xsl:text>
      <xsl:value-of select="(.//*[local-name()='measurementSiteNumberOfLanes'])[1]"/><xsl:text>|</xsl:text>
      <xsl:value-of select="(.//*[local-name()='carriageway'])[1]"/><xsl:text>|</xsl:text>
      <xsl:value-of select="(.//*[local-name()='lane'])[1]"/><xsl:text>|</xsl:text>
      <xsl:value-of select="(.//*[local-name()='alertCDirectionCoded'])[1]"/><xsl:text>|</xsl:text>
      <xsl:value-of select="(.//*[local-name()='specificLocation'])[1]"/><xsl:text>|</xsl:text>
      <xsl:value-of select="(.//*[local-name()='alertCLocationTableNumber'])[1]"/><xsl:text>|</xsl:text>
      <xsl:value-of select="(.//*[local-name()='alertCLocationTableVersion'])[1]"/><xsl:text>|</xsl:text>
      <xsl:value-of select="(.//*[local-name()='latitude'])[1]"/><xsl:text>|</xsl:text>
      <xsl:value-of select="(.//*[local-name()='longitude'])[1]"/><xsl:text>&#10;</xsl:text>
    </xsl:for-each>
  </xsl:template>
</xsl:stylesheet>
